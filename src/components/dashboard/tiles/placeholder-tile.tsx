"use client";

import { Link2, X } from "lucide-react";
import type { ReactNode } from "react";
import { glassClass } from "@/components/glass/glass";
import { choosePrompt, KIND_INFO } from "@/lib/dashboard/catalog";
import { homeKitCameraId, isSlot, type TileConfig } from "@/lib/dashboard/layout";
import { useMinute } from "../widgets/use-minute";
import { relativeTime } from "./state-tile";
import { TILE_ICON_COMPONENTS } from "./tile-icons";
import cameraStyles from "../camera-tile.module.css";
import styles from "./placeholder-tile.module.css";

interface PlaceholderTileProps {
  tile: TileConfig;
  /** The link points at something that is gone, rather than nothing yet. */
  missing: boolean;
  onLink: () => void;
  interactive?: boolean;
  /** For an Apple Home camera: when the Hearth app last sent a picture of it. */
  snapshotAt?: string;
  /** For an Apple Home camera: hides it on the web for this person. */
  onDismiss?: () => void;
}

/** A tile that is not showing anything yet, such as a template's slot: tap it to choose the device it stands for. An Apple Home camera only plays
 * in the Hearth app on a device in that home, so here it shows the last picture the app sent, or a quiet stand-in. */
export function PlaceholderTile({ tile, missing, onLink, interactive = true, snapshotAt, onDismiss }: PlaceholderTileProps) {
  const info = KIND_INFO[tile.kind];
  const Icon = TILE_ICON_COMPONENTS[tile.icon ?? info.icon];
  const compact = tile.size === "1x1";
  const homeKitId = homeKitCameraId(tile.link);
  if (homeKitId) {
    const name = tile.label ?? "Apple Home camera";
    const dismiss = interactive && onDismiss && (
      <button type="button" className={`${glassClass("pill")} ${styles.dismiss}`} onClick={onDismiss} aria-label={`Hide ${name} here`} title="Hide here">
        <X size={14} strokeWidth={1.75} aria-hidden="true" />
      </button>
    );
    if (snapshotAt) return <HomeKitSnapshot id={homeKitId} name={name} at={snapshotAt} dismiss={dismiss} />;
    return (
      <div className={`${glassClass("panel")} ${styles.tile}`} data-size={tile.size} data-away="">
        <span className={styles.icon} aria-hidden="true"><Icon size={compact ? 24 : 22} strokeWidth={1.75} /></span>
        <span className={styles.text} role="img" aria-label={`${name}: view it in the Hearth app on a device in that home`}>
          <span className={styles.name}>{name}</span>
          {!compact && <span className={styles.hint}>{tile.label ? "Apple Home camera · view in the Hearth app" : "View in the Hearth app"}</span>}
        </span>
        {dismiss}
      </div>
    );
  }
  if (isSlot(tile.link)) {
    const prompt = choosePrompt(tile.kind);
    return (
      <button type="button" className={`${glassClass("panel")} ${styles.tile}`} data-size={tile.size} data-slot="" onClick={onLink} disabled={!interactive} aria-label={prompt}>
        <span className={styles.icon} aria-hidden="true"><Icon size={compact ? 24 : 22} strokeWidth={1.75} /></span>
        <span className={styles.prompt}>{prompt}</span>
      </button>
    );
  }
  return (
    <button type="button" className={`${glassClass("panel")} ${styles.tile}`} data-size={tile.size} onClick={onLink} disabled={!interactive} aria-label={`${tile.label ?? info.label}: ${missing ? "the linked device is gone, choose another" : "choose what it shows"}`}>
      <span className={styles.icon} aria-hidden="true"><Icon size={compact ? 24 : 22} strokeWidth={1.75} /></span>
      <span className={styles.text}>
        <span className={styles.name}>{tile.label ?? info.label}</span>
        {!compact && <span className={styles.hint}><Link2 size={12} strokeWidth={2} aria-hidden="true" /> {missing ? "Device not found. Link another" : "Tap to link a device"}</span>}
      </span>
    </button>
  );
}

function HomeKitSnapshot({ id, name, at, dismiss }: { id: string; name: string; at: string; dismiss: ReactNode }) {
  const now = useMinute();
  return (
    <figure className={`${glassClass()} ${cameraStyles.tile} ${cameraStyles.fill}`} data-state="snapshot">
      {/* eslint-disable-next-line @next/next/no-img-element -- an authenticated JPEG that must bypass the image optimiser */}
      <img className={cameraStyles.media} src={`/api/v1/homekit/cameras/${encodeURIComponent(id)}/snapshot?at=${encodeURIComponent(at)}`} alt={`Last picture from ${name}`} />
      <figcaption className={`${glassClass("pill")} ${cameraStyles.caption}`}>
        <span className={cameraStyles.dot} aria-hidden="true" />
        <span className={cameraStyles.name}>{name}</span>
        {now !== null && <span className={cameraStyles.badge}>Last seen {relativeTime(at, now)}</span>}
      </figcaption>
      {dismiss}
    </figure>
  );
}
