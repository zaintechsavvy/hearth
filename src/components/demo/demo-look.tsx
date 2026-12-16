"use client";

import { useLayoutEffect } from "react";

const DEMO_TILE_OPACITY = "0.15";

/** Dresses the demo dark with 15% frosted tiles over the blurred Lake whatever the visitor has saved, and puts their look back on the way out. */
export function DemoLook() {
  useLayoutEffect(() => {
    const root = document.documentElement;
    const before = { theme: root.dataset.theme, glass: root.dataset.glass, opacity: root.style.getPropertyValue("--tile-opacity") };
    root.dataset.theme = "dark";
    root.dataset.glass = "frosted";
    root.style.setProperty("--tile-opacity", DEMO_TILE_OPACITY);
    return () => {
      if (before.theme) root.dataset.theme = before.theme;
      if (before.glass) root.dataset.glass = before.glass;
      else delete root.dataset.glass;
      if (before.opacity) root.style.setProperty("--tile-opacity", before.opacity);
      else root.style.removeProperty("--tile-opacity");
    };
  }, []);
  return null;
}
