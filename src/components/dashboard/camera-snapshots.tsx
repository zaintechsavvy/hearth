"use client";

import { Play } from "lucide-react";
import { useEffect, useState, type ReactNode } from "react";
import { glassClass } from "@/components/glass/glass";
import { LIGHT, LIGHT_STILL_SECONDS } from "@/lib/light-mode";
import { useSnapshotFrame } from "./use-snapshot-frame";
import styles from "./camera-tile.module.css";

/** How long a tap on a snapshot camera plays live before it settles back to stills. */
const LIVE_FOR_MS = 120_000;

interface SnapshotCameraProps {
  name: string;
  /** The still to show; `frame`, from `useSnapshotFrame`, changes each refresh so the browser asks again. */
  still: (frame: number) => string;
  /** Seconds between stills. */
  every: number;
  /** The live view, shown for a while after a tap; without one the camera only shows stills. */
  live?: ReactNode;
  fill?: boolean;
}

const everyWords = (seconds: number) => seconds < 60 ? `Every ${seconds} s` : `Every ${Math.round(seconds / 60)} min`;

/**
 * A camera that shows a fresh still every so often instead of streaming, for a screen that is on all day: no video
 * is pulled until someone taps, which plays it live for two minutes. Nothing is fetched while the page is hidden.
 * In light mode there is no live view: stills come at most every 30 seconds, and a tap asks for a new one.
 */
export function SnapshotCamera({ name, still, every: chosen, live: video, fill = true }: SnapshotCameraProps) {
  const every = LIGHT ? Math.max(chosen, LIGHT_STILL_SECONDS) : chosen;
  const live = LIGHT ? undefined : video;
  const [playing, setPlaying] = useState(false);
  const [failed, setFailed] = useState(false);
  const [tapped, setTapped] = useState(0);
  const frame = Math.max(useSnapshotFrame(every * 1000, !playing), tapped);

  useEffect(() => {
    if (!playing) return;
    const timer = setTimeout(() => setPlaying(false), LIVE_FOR_MS);
    return () => clearTimeout(timer);
  }, [playing]);

  if (playing) return <>{live}</>;
  return (
    <figure className={`${glassClass()} ${styles.tile} ${fill ? styles.fill : ""}`} data-state="snapshot">
      {!failed && frame > 0 && (
        // eslint-disable-next-line @next/next/no-img-element -- an authenticated, refreshing JPEG that must bypass the image optimiser
        <img className={styles.media} src={still(frame)} alt={`Latest picture from ${name}`} onLoad={() => setFailed(false)} onError={() => setFailed(true)} />
      )}
      {LIGHT && <button type="button" className={styles.playLive} onClick={() => { setFailed(false); setTapped(Date.now()); }} aria-label={`Show a new picture from ${name}`} />}
      {live && (
        <button type="button" className={styles.playLive} onClick={() => setPlaying(true)} aria-label={`Watch ${name} live for two minutes`}>
          <span className={`${glassClass("pill")} ${styles.playBadge}`}><Play size={14} strokeWidth={2} aria-hidden="true" /> Live</span>
        </button>
      )}
      <figcaption className={`${glassClass("pill")} ${styles.caption}`}>
        <span className={styles.dot} aria-hidden="true" />
        <span className={styles.name}>{name}</span>
        <span className={styles.badge}>{failed ? "No picture" : everyWords(every)}</span>
      </figcaption>
    </figure>
  );
}
