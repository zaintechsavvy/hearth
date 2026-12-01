"use client";

import { Disc3, ListMusic, User } from "lucide-react";
import Link from "next/link";
import useSWR from "swr";
import { useHome } from "@/components/dashboard/use-home";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import type { MediaItem } from "@/lib/integrations/types";
import { CoverArt } from "./cover-art";
import { fetchJson, type FaceProps } from "./media-hooks";
import { TrackText } from "./track-text";
import { Transport } from "./transport";
import { usePlayHere, type Start } from "./use-spotify-start";
import styles from "./media-tile.module.css";

type Recent = { items: MediaItem[]; tracks: MediaItem[] } | { reconnect: true };

const KIND_ICONS = { track: Disc3, album: Disc3, artist: User, playlist: ListMusic, other: ListMusic };
const SHOWN = 8;

/** What plays now, then a row of what Spotify played lately: a tap on a cover plays it here. */
export function NowPlayingRecent({ device, send, interactive, opener, onOpen }: FaceProps) {
  const disabled = !interactive;
  return (
    <div className={styles.face} data-face="recent">
      <button ref={opener} type="button" className={styles.tap} aria-label={`Open ${device.name}`} aria-expanded={false} disabled={disabled} onClick={onOpen} />
      <CoverArt device={device} />
      <TrackText device={device} />
      <Transport device={device} send={send} disabled={disabled} size="bar" morph />
      <RecentCovers device={device} disabled={disabled} />
    </div>
  );
}

function RecentCovers({ device, disabled }: { device: MediaPlayerDevice; disabled: boolean }) {
  const { home } = useHome();
  const linked = Boolean(home?.spotifyLinked);
  const { data, error } = useSWR<Recent>(linked ? "/api/spotify/recent" : null, fetchJson, { revalidateOnFocus: false, refreshInterval: 10 * 60_000 });
  const { start, play, cancel } = usePlayHere(device);

  if (!linked || (data && "reconnect" in data)) {
    return (
      <p className={styles.recentNote}>
        <span>{linked ? "Reconnect Spotify to see recent plays." : "Link Spotify to start recent plays here."}</span>
        <Link href="/settings#spotify" className={styles.recentAction}>{linked ? "Reconnect" : "Link"}</Link>
      </p>
    );
  }
  if (start && start.phase !== "done") return <StartNote start={start} onCancel={cancel} />;
  if (error) return <p className={styles.recentNote}><span>Recent plays did not load just now.</span></p>;
  const items = data ? [...data.items, ...data.tracks].slice(0, SHOWN) : null;
  if (items && !items.length) return <p className={styles.recentNote}><span>Nothing played lately.</span></p>;
  return (
    <ul className={styles.recentRow} aria-label="Recently played" aria-busy={!items}>
      {(items ?? Array.from({ length: 4 }, () => null)).map((item, index) => {
        if (!item) return <li key={index}><span className={styles.recentCover} data-skeleton /></li>;
        const Icon = KIND_ICONS[item.kind];
        return (
          <li key={`${item.media.type}:${item.media.id}`}>
            <button type="button" className={styles.recentItem} aria-label={`Play ${item.title}${item.subtitle ? `, ${item.subtitle}` : ""}`} disabled={disabled || !item.playable || start?.phase === "starting"} onClick={() => void play(item)}>
              <span className={styles.recentCover} data-round={item.kind === "artist" || undefined}>
                {/* eslint-disable-next-line @next/next/no-img-element -- covers come from the music service as they are */}
                {item.artwork ? <img src={item.artwork} alt="" referrerPolicy="no-referrer" loading="lazy" /> : <Icon size={20} strokeWidth={1.5} aria-hidden="true" />}
              </span>
              <span className={styles.recentTitle}>{item.title}</span>
            </button>
          </li>
        );
      })}
    </ul>
  );
}

function StartNote({ start, onCancel }: { start: Start; onCancel: () => void }) {
  if (start.phase === "failed") return <p className={styles.recentNote} role="alert"><span>{start.error}</span><button type="button" className={styles.recentAction} onClick={onCancel}>Back</button></p>;
  const listening = start.phase === "listening";
  return (
    <p className={styles.recentNote} role="status">
      <span>{listening ? <>Say &ldquo;Hey Google, play Spotify&rdquo; to {start.name}</> : `Starting on ${start.name}…`}</span>
      {listening && <button type="button" className={styles.recentAction} onClick={onCancel}>Cancel</button>}
    </p>
  );
}
