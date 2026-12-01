"use client";

import { useEffect, useRef, useState, type KeyboardEvent, type PointerEvent } from "react";
import { livePosition, type MediaPlayerDevice } from "@/lib/devices/types";
import { haptic } from "@/lib/haptics";
import { DOUBLE_TAP_MS, nextTaps, seekTarget, sideOf, STREAK_MS, type SeekSide, type Taps } from "@/lib/media/seek-taps";
import type { Send } from "./media-hooks";

export interface Flash { side: SeekSide; streak: number; key: number }

/** How far a finger may travel and still count as a tap. */
const SLOP_PX = 12;
const KEYS: Record<string, SeekSide> = { j: "back", arrowleft: "back", l: "forward", arrowright: "forward" };
/** Targets whose own keys and taps come first. */
const OWN_INPUT = "input, textarea, select, [role='slider'], [contenteditable='true'], [data-taps='off']";

/**
 * Seeking ten seconds at a time: a double tap on either half of a zone, J and L or the arrow keys, and the skip
 * buttons, all adding to one streak. Seeks go through the player's own `send`, so the position shows at once and
 * holds until the player confirms it. Where the player cannot seek, a tap is only ever a single tap.
 */
export function useSeekTaps(device: MediaPlayerDevice, send: Send) {
  const taps = useRef<Taps | null>(null);
  const single = useRef<ReturnType<typeof setTimeout>>(undefined);
  const down = useRef<{ x: number; y: number } | null>(null);
  const count = useRef(0);
  const [flash, setFlash] = useState<Flash | null>(null);
  const { duration } = device;
  const seekable = device.can.seek && Boolean(duration) && device.position !== null;

  useEffect(() => {
    if (!flash) return;
    const timer = setTimeout(() => setFlash(null), STREAK_MS + 150);
    return () => clearTimeout(timer);
  }, [flash]);
  useEffect(() => () => clearTimeout(single.current), []);

  const step = (side: SeekSide, immediate: boolean, onSingle?: () => void) => {
    clearTimeout(single.current);
    if (!seekable || !duration) {
      onSingle?.();
      return false;
    }
    const next = nextTaps(taps.current, { at: performance.now(), side, position: livePosition(device) ?? 0, immediate });
    taps.current = next;
    if (next.streak === 0) {
      if (onSingle) single.current = setTimeout(onSingle, DOUBLE_TAP_MS);
      return false;
    }
    setFlash({ side: next.side, streak: next.streak, key: ++count.current });
    void send({ type: "seek", position: Math.round(seekTarget(next, duration)) });
    return true;
  };

  /**
   * Handlers for a zone whose halves seek on a double tap; `onSingle` runs for a lone tap, a moment later. The halves
   * are of the element itself, or of its descendant matching `area`; taps on descendants matching `ignore` are theirs.
   */
  const zone = (onSingle?: () => void, { area, ignore }: { area?: string; ignore?: string } = {}) => ({
    onPointerDown: (event: PointerEvent) => { down.current = { x: event.clientX, y: event.clientY }; },
    onPointerUp: (event: PointerEvent) => {
      const start = down.current;
      down.current = null;
      const rect = (area ? event.currentTarget.querySelector(area) : event.currentTarget)?.getBoundingClientRect();
      if (!start || !rect || Math.hypot(event.clientX - start.x, event.clientY - start.y) > SLOP_PX) return;
      if (ignore && (event.target as Element).closest(ignore)) return;
      const sought = step(sideOf(event.clientX, rect.left, rect.width), false, onSingle);
      if (sought && event.pointerType === "touch" && !(event.target as Element).closest("button, [role='button']")) haptic("tap");
    },
  });

  const onKeyDown = (event: KeyboardEvent) => {
    const side = KEYS[event.key.toLowerCase()];
    if (!side || !seekable || event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey) return;
    if ((event.target as Element).closest(OWN_INPUT)) return;
    event.preventDefault();
    step(side, true);
  };

  return { seekable, flash, zone, onKeyDown, skip: (side: SeekSide) => void step(side, true) };
}
