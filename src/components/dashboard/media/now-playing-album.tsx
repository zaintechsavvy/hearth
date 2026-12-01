"use client";

import { Music } from "lucide-react";
import { CoverArt } from "./cover-art";
import { usePosition, type FaceProps } from "./media-hooks";
import { ProgressRail } from "./progress-rail";
import { SkipButton } from "./skip-button";
import { TrackText } from "./track-text";
import { Transport } from "./transport";
import { useSeekTaps } from "./use-seek-taps";
import styles from "./media-tile.module.css";

/** A small player on the cover: title and artist over a shade, the rail, and every control. A tap on the cover opens the full player. */
export function NowPlayingAlbum({ device, send, interactive, opener, onOpen }: FaceProps) {
  const position = usePosition(device);
  const seek = useSeekTaps(device, send);
  const disabled = !interactive;
  return (
    <div className={styles.face} data-face="album" data-art={device.artwork ? "" : undefined}>
      <button ref={opener} type="button" className={styles.tap} aria-label={`Open ${device.name}`} aria-expanded={false} disabled={disabled} onClick={onOpen} />
      {device.artwork ? <CoverArt device={device} className={styles.faceArt} /> : <span className={styles.faceMark} aria-hidden="true"><Music size={28} strokeWidth={1.5} /></span>}
      <div className={styles.faceInfo}>
        <TrackText device={device} />
        <ProgressRail position={position} duration={device.duration} />
        <div className={styles.faceOps}>
          {seek.seekable && <SkipButton side="back" disabled={disabled} onSkip={seek.skip} />}
          <Transport device={device} send={send} disabled={disabled} size="mini" morph />
          {seek.seekable && <SkipButton side="forward" disabled={disabled} onSkip={seek.skip} />}
        </div>
      </div>
    </div>
  );
}
