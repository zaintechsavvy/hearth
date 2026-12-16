"use client";

import dynamic from "next/dynamic";
import { useEffect, useMemo } from "react";
import { applyGradientVars, applyPhotoVars, clearGradientState, shownColors, styleOf } from "@/components/shell/background-vars";
import { useHtmlPreference } from "@/components/shell/use-html-preference";
import { usePrefersReducedMotion } from "@/components/shell/use-reduced-motion-preference";
import { useResolvedTheme } from "@/components/shell/use-resolved-theme";
import { useStoredJson } from "@/components/shell/use-stored-json";
import {
  DEFAULT_GRADIENT, DEFAULT_WALLPAPER, GRADIENT_KEY, PLAIN_WALLPAPER, isBuiltInPhoto, isMesh, MESH_PALETTES, PHOTO_KEY, shownPhoto, shownWallpaper, WALLPAPER_KEY,
  type CustomGradient, type PhotoBackground, type Wallpaper as WallpaperName,
} from "@/lib/theme";
import { usePhotoInk } from "./photo-ink";
import styles from "./wallpaper.module.css";

const MeshBackdrop = dynamic(() => import("./mesh-backdrop"), { ssr: false });


/**
 * The backdrop behind the glass. Still presets and smooth gradients are pure CSS; mesh presets and flowing
 * gradients draw a slow Paper Shaders gradient over a CSS blend of the same colours, which is all that shows before
 * the shader loads or with reduced motion turned on. Photos are the person's uploads or a built-in photo preset, and
 * both mark `<html>` with `data-photo`. The preset comes from `data-wallpaper` on `<html>`.
 */
export function Wallpaper({ plain = false, preset }: { plain?: boolean; preset?: WallpaperName }) {
  const [stored] = useHtmlPreference<WallpaperName>(WALLPAPER_KEY, "wallpaper", DEFAULT_WALLPAPER);
  const [gradient] = useStoredJson<CustomGradient>(GRADIENT_KEY, DEFAULT_GRADIENT);
  const [storedPhoto] = useStoredJson<PhotoBackground | null>(PHOTO_KEY, null);
  // Signed-out pages, the landing and sign-in, wear the default backdrop: a photo of someone's own cannot load there.
  const theme = useResolvedTheme();
  const wallpaper = preset ?? (plain ? PLAIN_WALLPAPER : shownWallpaper(stored, theme));
  const own = !plain && !preset;
  const photo = useMemo(() => shownPhoto(wallpaper, own ? storedPhoto : null, theme), [wallpaper, own, storedPhoto, theme]);
  const still = usePrefersReducedMotion();
  usePhotoInk(photo, theme);
  useEffect(() => {
    const root = document.documentElement;
    root.dataset.wallpaper = wallpaper;
    root.toggleAttribute("data-photo", wallpaper === "photo" || isBuiltInPhoto(wallpaper));
    if (wallpaper === "gradient") applyGradientVars(gradient, theme);
    else clearGradientState();
    if (isBuiltInPhoto(wallpaper)) root.dataset.backdrop = "dark";
    if (photo) applyPhotoVars(photo);
  }, [wallpaper, gradient, photo, theme]);
  return (
    <>
      <div className={styles.wallpaper} aria-hidden="true">
        {isMesh(wallpaper) && <MeshBackdrop key={wallpaper} colors={MESH_PALETTES[wallpaper]} still={still} />}
        {wallpaper === "gradient" && styleOf(gradient) === "flowing" && (
          <MeshBackdrop colors={shownColors(gradient, theme)} still={still || gradient.motion === 0} motion={gradient.motion} swirl={gradient.swirl} distortion={gradient.distortion} grain={gradient.grain} />
        )}
        {photo && <span className={styles.photo} />}
        <span className={styles.light} />
        <span className={styles.veil} />
        <span className={styles.grain} />
      </div>
      <span className={`${styles.edge} ${styles.edgeTop}`} aria-hidden="true" />
      <span className={`${styles.edge} ${styles.edgeBottom}`} aria-hidden="true" />
    </>
  );
}
