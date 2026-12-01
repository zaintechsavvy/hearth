"use client";

import { Music, Pause, Play, SkipForward } from "lucide-react";
import { CoverArt } from "./cover-art";
import { usePosition, type FaceProps } from "./media-hooks";
import { ProgressRail } from "./progress-rail";
import styles from "./media-tile.module.css";

/** One cell: the cover filling it, a big play and pause in the middle, and next in the corner. A tap anywhere else opens the player. */
export function NowPlayingCover({ device, send, interactive, opener, onOpen }: FaceProps) {
  const position = usePosition(device);
  const playing = device.state === "playing";
  const disabled = !interactive;
  return (
    <div className={styles.face} data-face="cover" data-art={device.artwork ? "" : undefined}>
      <button ref={opener} type="button" className={styles.tap} aria-label={`Open ${device.name}${device.title ? `, playing ${device.title}` : ""}`} aria-expanded={false} disabled={disabled} onClick={onOpen} />
      {device.artwork ? <CoverArt device={device} className={styles.faceArt} /> : <span className={styles.faceIdle} aria-hidden="true"><Music size={16} strokeWidth={1.75} /><span>{device.name}</span></span>}
      <button type="button" className={styles.op} data-lead data-big aria-label={playing ? "Pause" : "Play"} disabled={disabled} onClick={() => void send({ type: "media", action: playing ? "pause" : "play" })}>
        {playing ? <Pause size={24} strokeWidth={0} fill="currentColor" aria-hidden="true" /> : <Play size={24} strokeWidth={0} fill="currentColor" className={styles.playGlyph} aria-hidden="true" />}
      </button>
      {device.can.next && (
        <button type="button" className={styles.op} data-corner aria-label="Next" disabled={disabled} onClick={() => void send({ type: "media", action: "next" })}>
          <SkipForward size={18} strokeWidth={1.75} fill="currentColor" strokeLinejoin="round" aria-hidden="true" />
        </button>
      )}
      <ProgressRail position={position} duration={device.duration} />
    </div>
  );
}
