"use client";

import { AnimatePresence, LayoutGroup, motion, useReducedMotion } from "motion/react";
import { useEffect, useRef, useState, useSyncExternalStore, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import { motionTokens } from "@/components/arc/lib/motion-tokens";
import { useHome } from "@/components/dashboard/use-home";
import { glassClass, glassSheetClass } from "@/components/glass/glass";
import type { MusicLayout } from "@/lib/dashboard/layout";
import type { DeviceCommand, MediaPlayerDevice } from "@/lib/devices/types";
import { useCoverTint, type Send, type View } from "./media-hooks";
import { NowPlayingAlbum } from "./now-playing-album";
import { NowPlayingBar } from "./now-playing-bar";
import { NowPlayingCover } from "./now-playing-cover";
import { NowPlayingRecent } from "./now-playing-recent";
import { NowPlayingUpNext } from "./now-playing-up-next";
import { Player } from "./player";
import { usePlayerRequests } from "./player-requests";
import { useLivePlayer } from "./use-live-player";
import styles from "./media-tile.module.css";

interface MediaTileProps {
  /** The tile's own id, so two tiles of one player each morph on their own. */
  tileId: string;
  device: MediaPlayerDevice;
  /** A player tile shows the full player in place; every other face opens into it over the page. */
  layout: MusicLayout;
  interactive: boolean;
  onCommand: (command: DeviceCommand) => Promise<void>;
}

const FACES = { bar: NowPlayingBar, cover: NowPlayingCover, album: NowPlayingAlbum, upnext: NowPlayingUpNext, recent: NowPlayingRecent };
const subscribeNothing = () => () => {};
let mounted = 0;

/** Now playing, as a tile that opens into the full player and folds back as one. */
export function MediaTile({ tileId, device: reported, layout, interactive, onCommand }: MediaTileProps) {
  const [open, setOpen] = useState(false);
  // Each mount morphs on its own: a tile mounted again, as when switching rooms, must not glide in from where the
  // last one stood.
  const [mount] = useState(() => ++mounted);
  const [view, setView] = useState<View>("controls");
  const { home } = useHome();
  const reduce = useReducedMotion();
  const client = useSyncExternalStore(subscribeNothing, () => true, () => false);
  const opener = useRef<HTMLButtonElement>(null);
  const live = useLivePlayer(reported, onCommand, open || layout === "player");
  const device = live.device;
  const tint = useCoverTint(device.artwork);
  const transition = reduce ? { duration: 0 } : motionTokens.spring.morph;
  const send: Send = command => live.send(command).catch(() => {});
  const openPlayer = () => { setView(!device.title && home?.spotifyLinked ? "library" : "controls"); setOpen(true); };
  usePlayerRequests(reported.id, () => { if (interactive && layout !== "player") openPlayer(); });
  const look = { "data-tinted": tint ? "" : undefined, "data-playing": device.state === "playing" ? "" : undefined, style: tint ? { "--tint": tint } as CSSProperties : undefined };

  useEffect(() => {
    if (!open) return;
    const onKey = (event: globalThis.KeyboardEvent) => {
      if (event.key !== "Escape") return;
      if (view !== "controls") setView("controls");
      else close();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  });

  function close() {
    setOpen(false);
    setView("controls");
    requestAnimationFrame(() => opener.current?.focus());
  }

  if (layout === "player") {
    return <div className={`${glassClass("panel")} ${styles.tile}`} {...look}><Player device={device} send={send} interactive={interactive} view={view} onView={setView} spotify={live.spotify} /></div>;
  }

  const Face = FACES[layout];
  return (
    <LayoutGroup id={`media-${tileId}-${mount}`}>
      {open ? <div className={styles.lifted} aria-hidden="true" /> : (
        <motion.div layoutId="card" className={`${glassClass("panel")} ${styles.tile}`} {...look} style={{ ...look.style, borderRadius: 26 }} transition={transition}>
          <Face device={device} send={send} interactive={interactive} opener={opener} onOpen={openPlayer} spotify={live.spotify} />
        </motion.div>
      )}
      {client && createPortal(
        <AnimatePresence>
          {open && (
            <motion.div key="scrim" className={styles.scrim} initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} transition={{ duration: reduce ? 0 : 0.2 }} onClick={close} />
          )}
          {open && (
            <div key="stage" className={styles.stage}>
              <motion.div layoutId="card" role="dialog" aria-modal="true" aria-label={`${device.name}, now playing`} className={`${glassSheetClass} ${styles.card}`} {...look} style={{ ...look.style, borderRadius: 0 }} transition={transition}>
                <Player device={device} send={send} interactive={interactive} view={view} onView={setView} spotify={live.spotify} autoFocus onCollapse={close} />
              </motion.div>
            </div>
          )}
        </AnimatePresence>,
        document.body,
      )}
    </LayoutGroup>
  );
}
