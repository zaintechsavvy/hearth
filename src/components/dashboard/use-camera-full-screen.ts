"use client";

import { useEffect, useState, type RefObject } from "react";
import { PHONE_QUERY } from "@/lib/phone";

type WebKitDocument = Document & { webkitFullscreenElement?: Element | null; webkitExitFullscreen?: () => Promise<void> | void };
type WebKitVideo = HTMLVideoElement & { webkitEnterFullscreen?: () => void };
type LockableOrientation = ScreenOrientation & { lock?: (orientation: "landscape") => Promise<void> };

const fullScreenElement = () => document.fullscreenElement ?? (document as WebKitDocument).webkitFullscreenElement ?? null;

/**
 * Shows a camera's frame full screen: the browser's own full screen where it has one, and otherwise, as in an iPad
 * home screen app or on an iPhone, the frame lifted into the top layer as a popover filling the window. The frame
 * stays where it is in the page, so a live stream keeps playing without reconnecting. `active` is either, so the
 * button that opened it can close it. A phone turns to landscape where the browser allows it, and an iPhone, which
 * has no full screen for a frame, hands playing video to its own player, which turns with the phone.
 */
export function useCameraFullScreen(frame: RefObject<HTMLElement | null>, video?: RefObject<HTMLVideoElement | null>) {
  const [lifted, setLifted] = useState(false);
  const [native, setNative] = useState(false);

  const close = () => {
    const element = frame.current;
    if (element && fullScreenElement() === element) {
      void (document.exitFullscreen?.() ?? (document as WebKitDocument).webkitExitFullscreen?.());
      return;
    }
    if (element?.matches(":popover-open")) element.hidePopover();
    element?.removeAttribute("popover");
    setLifted(false);
  };

  const open = async () => {
    const element = frame.current;
    if (!element) return;
    const phone = matchMedia(PHONE_QUERY).matches;
    if (document.fullscreenEnabled && typeof element.requestFullscreen === "function") {
      try {
        await element.requestFullscreen();
        if (phone) void (screen.orientation as LockableOrientation).lock?.("landscape").catch(() => {});
        return;
      } catch {
        // Refused, as some browsers do inside an installed app: fall back to filling the window.
      }
    }
    const player: WebKitVideo | null | undefined = video?.current;
    if (phone && player && !player.hidden && player.videoWidth && player.webkitEnterFullscreen) {
      // iOS pauses inline video as its player closes.
      player.addEventListener("webkitendfullscreen", () => void player.play().catch(() => {}), { once: true });
      player.webkitEnterFullscreen();
      return;
    }
    if (typeof element.showPopover !== "function") return;
    element.setAttribute("popover", "manual");
    element.showPopover();
    setLifted(true);
  };

  useEffect(() => {
    const onChange = () => setNative(Boolean(frame.current) && fullScreenElement() === frame.current);
    document.addEventListener("fullscreenchange", onChange);
    document.addEventListener("webkitfullscreenchange", onChange);
    return () => {
      document.removeEventListener("fullscreenchange", onChange);
      document.removeEventListener("webkitfullscreenchange", onChange);
    };
  }, [frame]);

  useEffect(() => {
    if (!lifted) return;
    // Caught on the way down, so a dialog the camera sits in stays open and only the full screen view closes.
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      event.stopPropagation();
      close();
    };
    addEventListener("keydown", onKey, true);
    return () => removeEventListener("keydown", onKey, true);
  });

  const active = lifted || native;
  return { active, toggle: () => void (active ? close() : open()) };
}
