"use client";

import { Disc3, ListMusic } from "lucide-react";
import Link from "next/link";
import useSWR from "swr";
import { useHome } from "@/components/dashboard/use-home";
import type { MediaItem } from "@/lib/integrations/types";
import { fetchJson, type FaceProps } from "./media-hooks";
import { OutputIcon } from "./output-icon";
import { usePlayHere, type Start } from "./use-spotify-start";
import styles from "./media-tile.module.css";

export const RECENT_KEY = "/api/spotify/recent";

type Recent = { items: MediaItem[]; tracks: MediaItem[] } | { reconnect: true };

const SHOWN = 8;

/** The albums and playlists Spotify played lately, in a row: a tap plays one on this tile's speaker. */
export function RecentlyPlayed({ device, interactive, opener, onOpen }: FaceProps) {
  const disabled = !interactive;
  const { home } = useHome();
  const linked = Boolean(home?.spotifyLinked);
  const { data, error } = useSWR<Recent>(linked ? RECENT_KEY : null, fetchJson, { revalidateOnFocus: false, refreshInterval: 10 * 60_000 });
  const { start, play, cancel, where } = usePlayHere(device);
  const target = device.platform === "spotify" && !device.output ? null : where;
  const items = data && !("reconnect" in data) ? data.items.filter(item => item.kind === "album" || item.kind === "playlist").slice(0, SHOWN) : null;

  const body = !linked || (data && "reconnect" in data) ? (
    <p className={styles.recentNote}>
      <span>{linked ? "Reconnect Spotify to see what you played." : "Link Spotify to play recent albums here."}</span>
      <Link href="/settings#spotify" className={styles.recentAction}>{linked ? "Reconnect" : "Link"}</Link>
    </p>
  ) : start && start.phase !== "done" ? <StartNote start={start} onCancel={cancel} />
    : error ? <p className={styles.recentNote}><span>Recent plays did not load just now.</span></p>
    : items && !items.length ? <p className={styles.recentNote}><span>Nothing played lately.</span></p>
    : (
      <ul className={styles.recentRow} aria-label="Recently played" aria-busy={!items}>
        {(items ?? Array.from({ length: 3 }, () => null)).map((item, index) => {
          if (!item) return <li key={index}><span className={styles.recentItem} data-skeleton><span className={styles.recentCover} /></span></li>;
          const Icon = item.kind === "album" ? Disc3 : ListMusic;
          return (
            <li key={`${item.media.type}:${item.media.id}`}>
              <button type="button" className={styles.recentItem} aria-label={`Play ${item.title}${target ? ` on ${target}` : ""}`} disabled={disabled || !item.playable || start?.phase === "starting"} onClick={() => void play(item)}>
                <span className={styles.recentCover}>
                  {/* eslint-disable-next-line @next/next/no-img-element -- covers come from the music service as they are */}
                  {item.artwork ? <img src={item.artwork} alt="" referrerPolicy="no-referrer" loading="lazy" /> : <Icon size={20} strokeWidth={1.5} aria-hidden="true" />}
                </span>
                <span className={styles.recentText}>
                  <span className={styles.recentTitle}>{item.title}</span>
                  {item.subtitle && <span className={styles.recentBy}>{item.subtitle}</span>}
                </span>
              </button>
            </li>
          );
        })}
      </ul>
    );

  return (
    <div className={styles.face} data-face="recent">
      <button ref={opener} type="button" className={styles.tap} aria-label={`Open ${device.name}`} aria-expanded={false} disabled={disabled} onClick={onOpen} />
      <div className={styles.recentHead}>
        <span className={styles.recentHeading}>Recently played</span>
        {target && <span className={styles.recentWhere}><OutputIcon name={device.output ?? device.name} size={14} /><span>{target}</span></span>}
      </div>
      {body}
    </div>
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
