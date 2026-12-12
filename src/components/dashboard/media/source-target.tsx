"use client";

import { Check, ChevronDown } from "lucide-react";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import { OutputIcon } from "./output-icon";
import styles from "./media-tile.module.css";

/** Where a pick from Music Assistant or Jellyfin plays, which opens the speakers the source can play on. */
export function SourceTargetButton({ target, open, disabled, onToggle }: { target: MediaPlayerDevice | null; open: boolean; disabled: boolean; onToggle: () => void }) {
  const name = target?.name ?? "Choose a speaker";
  return (
    <button type="button" className={styles.target} aria-expanded={open} aria-label={`Playing on ${name}. Choose where it plays`} disabled={disabled} onClick={onToggle}>
      <OutputIcon name={target?.name ?? null} size={14} />
      <span>{name}</span>
      <ChevronDown size={14} strokeWidth={1.75} aria-hidden="true" />
    </button>
  );
}

export function SourceTargets({ speakers, target, disabled, onPick }: { speakers: MediaPlayerDevice[]; target: MediaPlayerDevice | null; disabled: boolean; onPick: (speaker: MediaPlayerDevice) => void }) {
  if (!speakers.length) return <p className={styles.note}>No speaker here can play this library yet.</p>;
  return (
    <div className={styles.rows} role="list" aria-label="Play on">
      {speakers.map(speaker => {
        const current = speaker.id === target?.id;
        const detail = speaker.state === "playing" && speaker.title ? `Playing ${speaker.title}` : null;
        return (
          <div key={speaker.id} role="listitem">
            <button type="button" className={styles.row} data-current={current || undefined} aria-pressed={current} disabled={disabled} onClick={() => onPick(speaker)}>
              <span className={styles.rowIcon} data-on={current || undefined}><OutputIcon name={speaker.name} size={18} /></span>
              <span className={styles.rowText}>
                <span className={styles.rowName}>{speaker.name}</span>
                {(speaker.room || detail) && <span className={styles.rowMeta}>{[speaker.room !== speaker.name ? speaker.room : null, detail].filter(Boolean).join(" · ")}</span>}
              </span>
              {current && <Check size={18} strokeWidth={2} aria-hidden="true" />}
            </button>
          </div>
        );
      })}
    </div>
  );
}
