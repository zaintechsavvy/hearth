import { BatteryLow, CircleCheck, WifiOff } from "lucide-react";
import { glassClass } from "@/components/glass/glass";
import type { TileConfig } from "@/lib/dashboard/layout";
import { healthIssues, type HealthIssue } from "@/lib/devices/health";
import type { Device } from "@/lib/devices/types";
import { relativeTime } from "../tiles/state-tile";
import styles from "./glance.module.css";

function detail(issue: HealthIssue, now: number | null) {
  if (issue.problem === "battery") return `Battery ${Math.round(issue.battery)}%`;
  return issue.since && now ? `Offline · last seen ${relativeTime(issue.since, now)}` : "Offline";
}

/** Devices that are offline and batteries running low, each opening its device when tapped. */
export function HealthTile({ tile, devices, now, interactive = true, onOpen }: { tile: TileConfig; devices: Device[]; now: number | null; interactive?: boolean; onOpen: (device: Device) => void }) {
  const issues = healthIssues(devices);
  if (issues.length === 0) {
    return (
      <section className={`${glassClass("panel")} ${styles.tile} ${styles.center}`} aria-label="Device health">
        <CircleCheck size={22} strokeWidth={1.75} aria-hidden="true" />
        <p className={styles.title}>All devices OK</p>
        {tile.size !== "4x2" && <p className={styles.meta}>Nothing offline, no batteries running low.</p>}
      </section>
    );
  }
  return (
    <section className={`${glassClass("panel")} ${styles.tile} ${styles.activityTile}`} data-size={tile.size} aria-label="Device health">
      <header className={styles.header}>
        <span className={styles.title}>Device health</span>
        <span className={styles.meta}>{issues.length === 1 ? "1 needs a look" : `${issues.length} need a look`}</span>
      </header>
      <ul className={`${styles.rows} ${styles.activityRows}`} data-wide={tile.size === "4x2" || undefined}>
        {issues.slice(0, 12).map(issue => {
          const Icon = issue.problem === "battery" ? BatteryLow : WifiOff;
          return (
            <li key={issue.device.id}>
              <button type="button" className={`${styles.row} ${styles.healthRow}`} data-warn disabled={!interactive} onClick={() => onOpen(issue.device)}>
                <span className={styles.activityIcon}><Icon size={15} strokeWidth={1.75} aria-hidden="true" /></span>
                <span className={styles.text}>
                  <span className={styles.rowName}>{issue.device.name}</span>
                  <span className={styles.meta}>{[detail(issue, now), issue.device.room].filter(Boolean).join(" · ")}</span>
                </span>
              </button>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
