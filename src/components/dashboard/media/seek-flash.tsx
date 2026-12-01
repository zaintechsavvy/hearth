"use client";

import { ChevronsLeft, ChevronsRight } from "lucide-react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { seekLabel } from "@/lib/media/seek-taps";
import type { Flash } from "./use-seek-taps";
import styles from "./media-tile.module.css";

/** The ripple, chevrons, and running total on the side a seek went. `bare` sits on the player's glass rather than on the cover. */
export function SeekFlash({ flash, bare = false }: { flash: Flash | null; bare?: boolean }) {
  const reduce = useReducedMotion();
  const Chevrons = flash?.side === "back" ? ChevronsLeft : ChevronsRight;
  return (
    <AnimatePresence>
      {flash && (
        <motion.span key={flash.side} className={styles.seekFlash} data-side={flash.side} data-bare={bare || undefined} aria-hidden="true"
          initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} transition={{ duration: reduce ? 0 : 0.18 }}>
          {!reduce && <span key={flash.key} className={styles.seekRipple} />}
          <Chevrons size={30} strokeWidth={2} />
          <span className={styles.seekLabel}>{seekLabel(flash)}</span>
        </motion.span>
      )}
    </AnimatePresence>
  );
}
