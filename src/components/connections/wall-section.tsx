"use client";

import { Download, Tablet } from "lucide-react";
import Link from "next/link";
import { useSyncExternalStore } from "react";
import { Button } from "@/components/arc/button/button";
import { Slider } from "@/components/arc/slider/slider";
import { Switch } from "@/components/arc/switch/switch";
import { useHome } from "@/components/dashboard/use-home";
import { Glass } from "@/components/glass/glass";
import { installPrompt } from "@/components/shell/service-worker";
import { useStoredJson } from "@/components/shell/use-stored-json";
import { LIGHT } from "@/lib/light-mode";
import { DEFAULT_WALL, WALL_KEY, type WallSettings } from "@/lib/wall";
import styles from "./connections.module.css";
import { DeviceChecklist } from "./device-checklist";
import { MomentSettings } from "./moment-settings";
import { MoreOptions } from "./more-options";
import { NightSettings } from "./night-settings";
import { RestingScreenSettings } from "./resting-screen-settings";
import { ScreenWakeSettings } from "./screen-wake-settings";
import { SettingsSection } from "./settings-section";

const WAKE_CLASSES = { motion: "Motion sensor", occupancy: "Presence sensor", door: "Door sensor", opening: "Opening sensor", garage: "Garage door sensor" } as const;
const standalone = () => matchMedia("(display-mode: standalone), (display-mode: fullscreen)").matches;

/** Turns this screen into a wall tablet. Settings stay on this device, so each tablet can behave differently; they show once the mode is on. */
export function WallSection() {
  const [stored, setSettings] = useStoredJson<WallSettings>(WALL_KEY, DEFAULT_WALL);
  const settings = { ...DEFAULT_WALL, ...stored };
  const { home } = useHome();
  const canInstall = useSyncExternalStore(installPrompt.subscribe, () => Boolean(installPrompt.get()), () => false);
  const installed = useSyncExternalStore(() => () => {}, standalone, () => false);
  const set = (patch: Partial<WallSettings>) => setSettings({ ...settings, ...patch });
  const sensors = (home?.devices ?? []).flatMap(device => device.kind === "binary_sensor" && Object.hasOwn(WAKE_CLASSES, device.sensorClass)
    ? [{ id: device.id, name: device.name, room: device.room, detail: WAKE_CLASSES[device.sensorClass as keyof typeof WAKE_CLASSES] }] : []);

  return (
    <SettingsSection id="wall" title="Wall tablet" description={<>A calm screen that stays on the wall.</>}>
      <Glass shape="panel" className={styles.group}>
        <div className={styles.row}>
          <Tablet className={styles.rowIcon} size={20} strokeWidth={1.75} aria-hidden="true" />
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Use this screen as a wall tablet</span>
            <span className={styles.rowMeta}>Full screen, always on, dimmed at night, and resting on a clock. <Link href="/guide#wall" className={styles.ledeLink}>How it works</Link></span>
            {LIGHT && settings.enabled && <span className={styles.rowMeta}>Wall tablets work best on a <Link href="/install" className={styles.ledeLink}>Hearth at home</Link>, as a Home Assistant add-on.</span>}
          </div>
          <div className={styles.rowActions}>
            <Switch aria-label="Use this screen as a wall tablet" checked={settings.enabled} onCheckedChange={enabled => {
              set({ enabled });
              if (enabled) void document.documentElement.requestFullscreen?.().catch(() => {});
            }} />
          </div>
        </div>
        <div className={styles.row}>
          <Download className={styles.rowIcon} size={20} strokeWidth={1.75} aria-hidden="true" />
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Install Hearth</span>
            <span className={styles.rowMeta}>
              {installed ? "Installed. Hearth opens in its own window." : canInstall ? "Opens full screen, with its own icon." : "On iPad or iPhone: Share, then Add to Home Screen."}
            </span>
          </div>
          {canInstall && !installed && <div className={styles.rowActions}><Button variant="secondary" onClick={() => void installPrompt.show()}>Install</Button></div>}
        </div>
      </Glass>
      {settings.enabled && (
        <>
          <Glass shape="panel" className={styles.group}>
            <RestingScreenSettings settings={settings} set={set} />
          </Glass>
          <Glass shape="panel" className={styles.group}>
            <ScreenWakeSettings settings={settings} set={set} />
            {sensors.length > 0 && (
              <div className={`${styles.row} ${styles.stacked}`}>
                <div className={styles.rowText}>
                  <span className={styles.rowTitle}>Wake when someone walks by</span>
                  <span className={styles.rowMeta}>Tick the sensors near this screen.</span>
                </div>
                <DeviceChecklist label="Wake sensors" items={sensors} chosen={settings.wakeSensors} onChange={wakeSensors => set({ wakeSensors })} />
              </div>
            )}
            <div className={styles.row}>
              <Switch label="A doorbell ring wakes the screen and shows the camera" checked={settings.doorbellCall} onCheckedChange={doorbellCall => set({ doorbellCall })} />
            </div>
          </Glass>
          <Glass shape="panel" className={styles.group}>
            <NightSettings settings={settings} set={set} />
            <MoreOptions>
              <MomentSettings settings={settings} set={set} devices={home?.devices ?? []} />
              <div className={`${styles.row} ${styles.stacked}`}>
                <div className={styles.rowText}>
                  <span className={styles.rowTitle}>Left open after dark</span>
                  <span className={styles.rowMeta}>A note when a door, window, or garage stays open after dark, with a way to close the garage.</span>
                </div>
                <Switch label="Remind me" checked={settings.openReminder} onCheckedChange={openReminder => set({ openReminder })} />
                {settings.openReminder && (
                  <Slider label="After" value={settings.openMinutes} min={5} max={60} step={5} format={value => `${value} min`} onValueChange={openMinutes => set({ openMinutes })} />
                )}
              </div>
            </MoreOptions>
          </Glass>
        </>
      )}
    </SettingsSection>
  );
}
