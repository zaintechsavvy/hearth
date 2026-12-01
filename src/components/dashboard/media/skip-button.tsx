import { RotateCcw, RotateCw } from "lucide-react";
import { SEEK_STEP, type SeekSide } from "@/lib/media/seek-taps";
import styles from "./media-tile.module.css";

/** A round button that steps ten seconds back or forward, the count inside its arrow. */
export function SkipButton({ side, disabled, onSkip }: { side: SeekSide; disabled: boolean; onSkip: (side: SeekSide) => void }) {
  const Icon = side === "back" ? RotateCcw : RotateCw;
  return (
    <button type="button" className={styles.op} data-skip aria-label={`${side === "back" ? "Back" : "Forward"} ${SEEK_STEP} seconds`} disabled={disabled} onClick={() => onSkip(side)}>
      <Icon size={28} strokeWidth={1.6} aria-hidden="true" />
      <span className={styles.skipCount} aria-hidden="true">{SEEK_STEP}</span>
    </button>
  );
}
