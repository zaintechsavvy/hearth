"use client";

import { Check, ChevronRight, Info, Star } from "lucide-react";
import { useState } from "react";
import { useHome } from "@/components/dashboard/use-home";
import { isCast, isFavourite, speakersFor, spotifyTargets, type Speaker } from "@/lib/devices/speakers";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import { GroupVolume } from "./group-volume";
import { useSourceDevice, type Send } from "./media-hooks";
import { OutputIcon } from "./output-icon";
import { useFavouriteSpeakers } from "./use-favourite-speakers";
import { useSpeakerWake, useSpotifyStart } from "./use-spotify-start";
import { ViewHead } from "./view-head";
import { WakeHint } from "./wake-hint";
import { WakeStatus } from "./wake-status";
import styles from "./media-tile.module.css";

/**
 * Every speaker in the home: the player's own outputs, such as Spotify Connect devices, speakers it groups with, and
 * the rest, which take the music over; Spotify moves to an idle speaker through the home's Spotify, which wakes it,
 * or for a Google speaker Home Assistant cannot start, asks for it by voice and moves there once it answers. A speaker
 * it cannot reach stays listed and says why. A group shows its volume above, all at once and per speaker. A speaker's Spotify input opens Spotify's library, since
 * switching the speaker to it plays nothing. A star marks the speakers someone listens on, which music tiles then
 * keep to.
 */
export function OutputPicker({ device, send, disabled, onDone, onLibrary }: { device: MediaPlayerDevice; send: Send; disabled: boolean; onDone?: () => void; onLibrary?: () => void }) {
  const { home, send: sendTo } = useHome();
  const [why, setWhy] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const linked = Boolean(home?.spotifyLinked);
  const wake = useSpeakerWake(linked);
  const { start, run: startSpotify, cancel } = useSpotifyStart();
  const favourites = useFavouriteSpeakers();
  const source = useSourceDevice(device);
  const devices = home?.devices ?? [];
  const speakers = speakersFor(device, devices, { library: Boolean(onLibrary), linked, wake });
  const busy = start?.phase === "starting";
  const run = (work: Promise<unknown>) => {
    setError(null);
    work.catch((failure: Error) => setError(failure.message || "That speaker did not answer."));
  };
  const woken = speakers.find(speaker => (speaker.via === "wake" || speaker.via === "voice") && speaker.device && wake && isCast(speaker.device, wake));

  const pick = (speaker: Speaker) => {
    if (speaker.via === "unreachable") return setWhy(why === speaker.key ? null : speaker.key);
    if (speaker.via === "library") return onLibrary?.();
    setWhy(null);
    if (speaker.via === "output" && speaker.output && !speaker.current) run(send({ type: "output", output: speaker.output }));
    if (speaker.via === "group" && speaker.device) run(speaker.grouped ? sendTo(speaker.device, { type: "unjoin" }) : send({ type: "join", members: [speaker.device.id] }));
    if ((speaker.via === "spotify" || speaker.via === "wake" || speaker.via === "voice") && speaker.device) {
      setError(null);
      void startSpotify(speaker.key, speaker.device, { media: null, speakers: spotifyTargets(speaker.device), device: speaker.device.id }, { voice: speaker.via === "voice" });
    }
    if (speaker.via === "move" && speaker.device && device.media) {
      const { id, type } = device.media;
      run(sendTo(speaker.device, { type: "playMedia", id, mediaType: type }).then(() => device.state === "playing" ? send({ type: "media", action: "pause" }) : undefined));
    }
  };

  const grouped = device.group.length > 1;
  return (
    <div className={styles.list}>
      <ViewHead title={grouped ? `Playing on ${device.group.length} speakers` : "Play on"} onBack={onDone} />
      {grouped && <GroupVolume device={device} send={send} disabled={disabled} onError={failure => setError(failure.message || "That speaker did not answer.")} />}
      {speakers.length === 0 && <p className={styles.note}>No other speakers in this home yet.</p>}
      <div className={styles.rows} role="list">
        {speakers.map(speaker => {
          const checked = speaker.current || Boolean(speaker.grouped);
          const detail = speaker.via === "group" ? (speaker.grouped ? "Playing together" : "Add to the group")
            : speaker.via === "move" ? (speaker.device?.state === "playing" && speaker.device.title ? `Playing ${speaker.device.title}` : "Move the music here")
            : speaker.via === "spotify" || speaker.via === "wake" || speaker.via === "voice" ? "Move Spotify here"
            : speaker.via === "unreachable" ? "Not reachable from here"
            : speaker.via === "library" ? "Open Spotify's playlists"
            : speaker.current ? "Playing here" : null;
          return (
            <div key={speaker.key} role="listitem" className={styles.speaker}>
              <div className={styles.speakerLine}>
                <button type="button" className={styles.row} data-current={checked || undefined} data-dim={speaker.via === "unreachable" || undefined}
                  aria-pressed={speaker.via === "unreachable" || speaker.via === "library" ? undefined : checked} aria-expanded={speaker.via === "unreachable" ? why === speaker.key : undefined}
                  disabled={disabled || busy || (speaker.via === "move" && !device.media)} onClick={() => pick(speaker)}>
                  <span className={styles.rowIcon} data-on={checked || undefined}><OutputIcon name={speaker.name} size={18} /></span>
                  <span className={styles.rowText}>
                    <span className={styles.rowName}>{speaker.name}</span>
                    {(speaker.room || detail) && <span className={styles.rowMeta}>{[speaker.room !== speaker.name ? speaker.room : null, detail].filter(Boolean).join(" · ")}</span>}
                  </span>
                  {speaker.via === "unreachable" ? <Info size={16} strokeWidth={1.75} className={styles.rowChevron} aria-hidden="true" />
                    : speaker.via === "group" ? <span className={styles.tick} data-on={speaker.grouped || undefined} aria-hidden="true">{speaker.grouped && <Check size={14} strokeWidth={2} />}</span>
                    : speaker.via === "library" ? <ChevronRight size={18} strokeWidth={1.75} className={styles.rowChevron} aria-hidden="true" />
                    : speaker.current ? <Check size={18} strokeWidth={2} aria-hidden="true" /> : null}
                </button>
                {speaker.via !== "library" && <StarButton name={speaker.via === "self" ? source.name : speaker.name} favourites={favourites} disabled={disabled} />}
              </div>
              {why === speaker.key && <p className={styles.callout}>{speaker.reason}</p>}
              {start?.key === speaker.key && <WakeStatus start={start} onCancel={cancel} />}
            </div>
          );
        })}
      </div>
      {error && <p className={styles.callout} role="alert">{error}</p>}
      {woken?.device && wake && <WakeHint method={wake.methods[woken.device.integrationId] ?? null} />}
    </div>
  );
}

function StarButton({ name, favourites, disabled }: { name: string; favourites: ReturnType<typeof useFavouriteSpeakers>; disabled: boolean }) {
  const on = isFavourite(favourites.names, name);
  return (
    <button type="button" className={styles.star} data-on={on || undefined} aria-pressed={on} aria-label={on ? `Remove ${name} from favourite speakers` : `Add ${name} to favourite speakers`} disabled={disabled} onClick={() => void favourites.toggle(name)}>
      <Star size={18} strokeWidth={1.75} fill={on ? "currentColor" : "none"} aria-hidden="true" />
    </button>
  );
}
