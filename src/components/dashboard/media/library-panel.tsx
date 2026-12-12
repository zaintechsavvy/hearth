"use client";

import { ChevronDown, Search, X } from "lucide-react";
import { useState } from "react";
import { useHome } from "@/components/dashboard/use-home";
import { useStoredJson } from "@/components/shell/use-stored-json";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import type { MediaItem } from "@/lib/integrations/types";
import { librarySources, sourceSpeakers, sourceTarget, type LibrarySource } from "@/lib/music/sources";
import { LibraryBrowse } from "./library-browse";
import { LibrarySearch } from "./library-search";
import { useDebounced } from "./media-hooks";
import { OutputIcon } from "./output-icon";
import { RecentShelf } from "./recent-shelf";
import { SourceTargetButton, SourceTargets } from "./source-target";
import { SpotifyPrompt } from "./spotify-prompt";
import { useSourcePlay } from "./use-source-play";
import { usePlayHere } from "./use-spotify-start";
import { ViewHead } from "./view-head";
import { WakeStatus } from "./wake-status";
import styles from "./media-tile.module.css";

/** This device's last chosen library. */
const SOURCE_KEY = "hearth-library-source";

/**
 * The home's music: Spotify signed in from Hearth, Music Assistant in Home Assistant, and each Jellyfin server, one at a
 * time behind a switcher. Each has its library and search. Spotify picks play on this player through Spotify Connect;
 * the others play on the speaker chosen in the header, this player itself where it can.
 */
export function LibraryPanel({ device, disabled, onBack, onOutputs }: { device: MediaPlayerDevice; disabled: boolean; onBack?: () => void; onOutputs?: () => void }) {
  const { home } = useHome();
  const devices = home?.devices ?? [];
  const sources = librarySources(devices, home?.integrations ?? []);
  const [stored, setStored] = useStoredJson<string | null>(SOURCE_KEY, null);
  const linked = Boolean(home?.spotifyLinked);
  const source = sources.find(item => item.id === stored) ?? (linked ? sources[0] : sources[1] ?? sources[0]);
  return (
    <SourcePanel key={source.id} source={source} sources={sources} device={device} disabled={disabled} linked={linked} onBack={onBack} onOutputs={onOutputs}
      onSource={next => setStored(next.id)} speakers={sourceSpeakers(source, devices)} fallback={sourceTarget(source, device, devices)} />
  );
}

function SourcePanel({ source, sources, device, disabled, linked, speakers, fallback, onBack, onOutputs, onSource }: {
  source: LibrarySource; sources: LibrarySource[]; device: MediaPlayerDevice; disabled: boolean; linked: boolean;
  speakers: MediaPlayerDevice[]; fallback: MediaPlayerDevice | null; onBack?: () => void; onOutputs?: () => void; onSource: (source: LibrarySource) => void;
}) {
  const [trail, setTrail] = useState<MediaItem[]>([]);
  const [query, setQuery] = useState("");
  const [picking, setPicking] = useState(false);
  const [picked, setPicked] = useState<string | null>(null);
  const spotify = usePlayHere(device);
  const target = speakers.find(speaker => speaker.id === picked) ?? fallback;
  const other = useSourcePlay(source, target);
  const searched = useDebounced(query.trim(), 280);
  const opened = trail.at(-1) ?? null;
  const isSpotify = source.kind === "spotify";
  const play = (item: MediaItem, shuffle?: boolean) => void (isSpotify ? spotify.play(item, shuffle) : other.play(item, shuffle));
  const busy = disabled || other.busy;

  const switcher = sources.length > 1 && !opened && (
    <div className={styles.sources} role="radiogroup" aria-label="Library">
      {sources.map(item => (
        <button key={item.id} type="button" role="radio" aria-checked={item.id === source.id} className={styles.source} onClick={() => onSource(item)}>{item.name}</button>
      ))}
    </div>
  );

  if (isSpotify && !linked) {
    return (
      <div className={styles.list}>
        <ViewHead title="Library" onBack={onBack} />
        {switcher}
        <SpotifyPrompt />
      </div>
    );
  }

  const open = (item: MediaItem) => setTrail([...trail, item]);

  return (
    <div className={styles.list} data-library>
      <ViewHead title={opened?.title ?? "Library"} onBack={opened ? () => setTrail(trail.slice(0, -1)) : onBack} backLabel={opened ? "Back" : undefined}>
        {isSpotify ? onOutputs && (
          <button type="button" className={styles.target} aria-label={`Playing on ${spotify.where}. Choose where it plays`} disabled={disabled} onClick={onOutputs}>
            <OutputIcon name={device.output ?? device.name} size={14} />
            <span>{spotify.where}</span>
            <ChevronDown size={14} strokeWidth={1.75} aria-hidden="true" />
          </button>
        ) : <SourceTargetButton target={target} open={picking} disabled={disabled} onToggle={() => setPicking(!picking)} />}
      </ViewHead>
      {picking ? <SourceTargets speakers={speakers} target={target} disabled={disabled} onPick={speaker => { setPicked(speaker.id); setPicking(false); }} /> : (
        <>
          {!opened && (
            <label className={styles.search}>
              <Search size={18} strokeWidth={1.75} aria-hidden="true" />
              <input type="search" className={styles.searchInput} value={query} onChange={event => setQuery(event.target.value)} disabled={disabled}
                onKeyDown={event => { if (event.key === "Enter") event.currentTarget.blur(); }}
                placeholder="What do you want to play?" aria-label={`Search ${source.name}`} enterKeyHint="search" autoComplete="off" spellCheck={false} />
              {query && <button type="button" className={styles.searchClear} aria-label="Clear the search" onClick={() => setQuery("")}><X size={16} strokeWidth={1.75} aria-hidden="true" /></button>}
            </label>
          )}
          {switcher}
          {isSpotify && spotify.start && <WakeStatus start={spotify.start} onCancel={spotify.cancel} />}
          {!isSpotify && !target && <p className={styles.callout}>Choose a speaker for {source.name} to play on.</p>}
          {other.note && <p className={styles.callout} role="status">{other.note}</p>}
          {!opened && query.trim()
            ? <LibrarySearch source={source} query={searched} device={device} disabled={busy} onOpen={open} onPlay={item => play(item)} />
            : (
              <>
                {!opened && isSpotify && <RecentShelf device={device} disabled={disabled} onOpen={open} onPlay={item => play(item)} />}
                <LibraryBrowse key={opened?.media.id ?? ""} source={source} item={opened} device={device} disabled={busy} onOpen={open} onPlay={play} />
              </>
            )}
        </>
      )}
    </div>
  );
}
