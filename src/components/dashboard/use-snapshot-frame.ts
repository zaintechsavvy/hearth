"use client";

import { useEffect, useState } from "react";

/**
 * When the still on screen was asked for, in milliseconds, for a camera picture's URL: it steps every `ms` while the
 * page is shown, at once when the page is shown again, and not at all while it is hidden. Steps fall on shared
 * boundaries, so tiles of one camera ask for the same URL and the browser's short cache answers all but the first.
 * Zero until the first step, so nothing is fetched twice on mount.
 */
export function useSnapshotFrame(ms: number, running = true) {
  const [frame, setFrame] = useState(0);
  useEffect(() => {
    if (!running) return;
    const step = (every: number) => { if (!document.hidden) setFrame(Math.floor(Date.now() / every) * every); };
    const tick = () => step(ms);
    const wake = () => step(1000);
    tick();
    const timer = setInterval(tick, ms);
    document.addEventListener("visibilitychange", wake);
    window.addEventListener("pageshow", wake);
    return () => {
      clearInterval(timer);
      document.removeEventListener("visibilitychange", wake);
      window.removeEventListener("pageshow", wake);
    };
  }, [ms, running]);
  return frame;
}
