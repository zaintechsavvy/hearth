"use client";

import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { ChevronDown, Library, ListMusic } from "lucide-react";
import { useId } from "react";
import { useStoredJson } from "@/components/shell/use-stored-json";
import { playingOn } from "@/lib/devices/speakers";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import { CoverArt } from "./cover-art";
import { FavouriteButton } from "./favourite-button";
import { LibraryPanel } from "./library-panel";
import type { Send, View } from "./media-hooks";
import { OutputIcon } from "./output-icon";
import { OutputPicker } from "./output-picker";
import { QueuePanel } from "./queue-panel";
import { SeekFlash } from "./seek-flash";
import { Timeline } from "./timeline";
import { TrackText } from "./track-text";
import { Transport } from "./transport";
import { useSeekTaps } from "./use-seek-taps";
import { VolumeControl } from "./volume-control";
import styles from "./media-tile.module.css";

interface PlayerProps {
  device: MediaPlayerDevice;
  send: Send;
  interactive: boolean;
  view: View;
  onView: (view: View) => void;
  autoFocus?: boolean;
  /** Kept current from Spotify itself, whose queue Up next then shows. */
  spotify?: boolean;
  /** Set when the player is open over the page, which it folds back into the bar. */
  onCollapse?: () => void;
}

/** This device's choice to show the open player without its cover. */
const COVER_KEY = "hearth-player-cover";
/** Taps on these are their own, never a seek or a tap on the player's glass. */
const OWN_TAPS = "button, a, input, label, [role='slider'], [data-taps='off']";

/**
 * The full player. The library, up next, and speakers open beside the controls on a wide screen and in their place
 * on a narrow one, where a small set of controls stays in the header.
 *
 * Open over the page, a tap on the cover hides it and a tap on the title brings it back. A double tap on either half
 * of the cover, or of the controls while it is hidden, seeks ten seconds; a single tap waits a moment so a double
 * tap never also hides the cover.
 */
export function Player({ device, send, interactive, view, onView, autoFocus, spotify = false, onCollapse }: PlayerProps) {
  const titleId = useId();
  const reduce = useReducedMotion();
  const disabled = !interactive;
  const fade = { initial: { opacity: 0, y: reduce ? 0 : 8 }, animate: { opacity: 1, y: 0 }, exit: { opacity: 0 }, transition: { duration: reduce ? 0 : 0.18 } };
  const toggle = (next: View) => onView(view === next ? "controls" : next);
  const back = () => onView("controls");
  const where = playingOn(device);
  const seek = useSeekTaps(device, send);
  const [cover, setCover] = useStoredJson(COVER_KEY, true);
  const bare = Boolean(onCollapse) && !cover;
  const hide = () => setCover(false);
  const show = () => setCover(true);
  return (
    <div className={styles.player} data-panel={view !== "controls" || undefined} data-bare={bare || undefined} onKeyDown={seek.onKeyDown} {...(bare ? seek.zone(show, { area: `.${styles.body}`, ignore: OWN_TAPS }) : {})}>
      {onCollapse && device.artwork && <span className={styles.ambient} style={{ backgroundImage: `url("${device.artwork}")` }} aria-hidden="true" />}
      {onCollapse && !bare && (
        <button type="button" className={styles.artZone} aria-label="Hide the cover" {...seek.zone(hide)} onClick={event => { if (event.detail === 0) hide(); }}>
          <CoverArt device={device} />
          <SeekFlash flash={seek.flash} />
        </button>
      )}
      {bare && <SeekFlash flash={seek.flash} bare />}
      <div className={styles.head}>
        {onCollapse ? (
          <button type="button" className={styles.headTap} aria-label={bare ? "Show the cover" : "Fold the player back"} onClick={bare ? show : onCollapse}>
            <CoverArt device={device} morph={false} className={styles.thumb} />
            <TrackText device={device} id={titleId} album />
          </button>
        ) : (
          <>
            <CoverArt device={device} />
            <TrackText device={device} id={titleId} album />
          </>
        )}
        <span className={styles.headOps}><Transport device={device} send={send} disabled={disabled} size="mini" /></span>
        <FavouriteButton device={device} disabled={disabled} />
        {onCollapse && <button type="button" className={styles.collapse} aria-label="Close the player" onClick={onCollapse}><ChevronDown size={22} strokeWidth={1.75} aria-hidden="true" /></button>}
      </div>
      <div className={styles.body}>
        <Timeline device={device} send={send} disabled={disabled} />
        <Transport device={device} send={send} disabled={disabled} size="large" morph autoFocus={autoFocus} onSkip={seek.seekable ? seek.skip : undefined} />
        {device.can.volume && <VolumeControl device={device} send={send} disabled={disabled} />}
      </div>
      <AnimatePresence mode="popLayout" initial={false}>
        {view !== "controls" && (
          <motion.section key={view} className={styles.panel} data-taps="off" {...fade}>
            {view === "library" && <LibraryPanel device={device} disabled={disabled} onBack={back} onOutputs={() => onView("outputs")} />}
            {view === "outputs" && <OutputPicker device={device} send={send} disabled={disabled} onDone={back} onLibrary={() => onView("library")} />}
            {view === "queue" && <QueuePanel device={device} send={send} disabled={disabled} spotify={spotify} onBack={back} />}
          </motion.section>
        )}
      </AnimatePresence>
      <nav className={styles.foot} aria-label="Player">
        <button type="button" className={styles.footButton} aria-pressed={view === "library"} disabled={disabled} onClick={() => toggle("library")}>
          <Library size={18} strokeWidth={1.75} aria-hidden="true" /><span>Library</span>
        </button>
        <button type="button" className={styles.footButton} aria-pressed={view === "queue"} disabled={disabled} onClick={() => toggle("queue")}>
          <ListMusic size={18} strokeWidth={1.75} aria-hidden="true" /><span>Up next</span>
        </button>
        <button type="button" className={styles.footButton} data-where aria-pressed={view === "outputs"} aria-label={`Playing on ${where}. Choose where it plays`} disabled={disabled} onClick={() => toggle("outputs")}>
          <OutputIcon name={device.output ?? device.name} size={18} /><span>{where}</span>
        </button>
      </nav>
    </div>
  );
}
