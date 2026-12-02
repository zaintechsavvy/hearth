"use client";

import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { Slider } from "@/components/arc/slider/slider";
import type { WallSettings } from "@/lib/wall";
import { ClockFaceSettings } from "./clock-face-settings";
import styles from "./connections.module.css";
import { PhotoFrameSettings } from "./photo-frame-settings";

type RestOn = "clock" | "photos" | "dark";
const REST_ON: Record<RestOn, Pick<WallSettings, "darkRest" | "frame">> = {
  clock: { darkRest: false, frame: false },
  photos: { darkRest: false, frame: true },
  dark: { darkRest: true, frame: false },
};

/** When the screen rests and on what: a clock face, your photos, or a dark screen, each with only its own options. */
export function RestingScreenSettings({ settings, set }: { settings: WallSettings; set: (patch: Partial<WallSettings>) => void }) {
  const restOn: RestOn = settings.darkRest ? "dark" : settings.frame ? "photos" : "clock";
  return (
    <>
      <div className={`${styles.row} ${styles.stacked}`}>
        <div className={styles.rowText}>
          <span className={styles.rowTitle}>Resting screen</span>
          <span className={styles.rowMeta}>
            {settings.idleMinutes === 0 ? "It rests only when you choose Rest the screen from its menu."
              : restOn === "dark" ? "A near-black screen. Moments and notices still show over it."
              : restOn === "photos" ? (settings.frameAtNight ? "Your photos drift by, with the time over them." : "Your photos by day, with the time over them, and a clock at night.")
              : "What this screen shows when no one is using it."}
          </span>
        </div>
        <Slider label="Rest after" value={settings.idleMinutes} min={0} max={30} format={value => value === 0 ? "Never" : `${value} min`} onValueChange={idleMinutes => set({ idleMinutes })} />
        <SegmentedControl label="Rest on" value={restOn} onValueChange={value => set(REST_ON[value as RestOn])}
          options={[{ value: "clock", label: "Clock" }, { value: "photos", label: "Photos" }, { value: "dark", label: "Dark screen" }]} />
        {restOn === "clock" && <ClockFaceSettings settings={settings} set={set} />}
      </div>
      {restOn === "photos" && <PhotoFrameSettings settings={settings} set={set} />}
      {restOn === "photos" && !settings.frameAtNight && (
        <div className={`${styles.row} ${styles.stacked}`}>
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Clock at night</span>
            <span className={styles.rowMeta}>Shown instead of photos at night.</span>
          </div>
          <ClockFaceSettings settings={settings} set={set} />
        </div>
      )}
    </>
  );
}
