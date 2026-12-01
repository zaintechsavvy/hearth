import { clamp } from "@/lib/devices/types";

/** Seconds one tap moves through the track. */
export const SEEK_STEP = 10;
/** How long a tap waits to be the first of a double tap before it counts as a single tap. */
export const DOUBLE_TAP_MS = 250;
/** How long after a seek another tap on the same side adds a further step, as a video player does. */
export const STREAK_MS = 700;

export type SeekSide = "back" | "forward";

/** The taps so far: `streak` steps taken from `base`, or 0 for a tap still waiting to be told single or double. */
export interface Taps {
  at: number;
  side: SeekSide;
  streak: number;
  base: number;
}

export interface Tap {
  at: number;
  side: SeekSide;
  /** Where the track is as the tap lands. */
  position: number;
  /** A key press or a button, which seeks at once rather than waiting for a second tap. */
  immediate?: boolean;
}

/** The half of a zone a tap at `x` lands in. */
export const sideOf = (x: number, left: number, width: number): SeekSide => (x - left < width / 2 ? "back" : "forward");

/**
 * The taps after one more. A second tap soon after a first seeks, and each further tap on that side while the seek
 * is fresh adds a step from where the first seek started, so three quick taps land 30 seconds away however slowly
 * the player confirms. A tap on the other side starts again from where the track now is.
 */
export function nextTaps(last: Taps | null, tap: Tap): Taps {
  const since = last ? tap.at - last.at : Infinity;
  if (last && last.streak > 0 && since <= STREAK_MS) {
    return last.side === tap.side ? { ...last, at: tap.at, streak: last.streak + 1 } : { at: tap.at, side: tap.side, streak: 1, base: tap.position };
  }
  if (tap.immediate) return { at: tap.at, side: tap.side, streak: 1, base: tap.position };
  if (last && last.streak === 0 && since <= DOUBLE_TAP_MS) return { at: tap.at, side: tap.side, streak: 1, base: last.base };
  return { at: tap.at, side: tap.side, streak: 0, base: tap.position };
}

/** Where the taps send the track, kept inside it. */
export const seekTarget = (taps: Taps, duration: number) => clamp(taps.base + (taps.side === "forward" ? 1 : -1) * taps.streak * SEEK_STEP, 0, duration);

/** What the taps say on screen: "+10 s", "−20 s". */
export const seekLabel = (taps: Pick<Taps, "side" | "streak">) => `${taps.side === "forward" ? "+" : "−"}${taps.streak * SEEK_STEP} s`;
