import type { TileIcon } from "@/lib/dashboard/layout";

export const ACTIVITY_CATEGORIES = ["lights", "doors", "sensors", "climate", "household", "automations", "system"] as const;
export type ActivityCategory = (typeof ACTIVITY_CATEGORIES)[number];
/** Where a change was made: from Hearth, in Apple Home, or in Home Assistant. */
export type ActivitySource = "hearth" | "apple-home" | "home-assistant";

export interface AlertSettings {
  doorbell: boolean;
  /** Leaks and smoke. */
  safety: boolean;
  /** Jammed locks. */
  locks: boolean;
  /** Minutes a door, gate, or garage may stay open before an alert; 0 never. */
  openMinutes: number;
  timers: boolean;
  medications: boolean;
}

export const DEFAULT_ALERTS: AlertSettings = { doorbell: true, safety: true, locks: true, openMinutes: 10, timers: true, medications: true };

export interface ActivityEntry {
  id: string;
  at: string;
  deviceId: string | null;
  name: string;
  room: string | null;
  what: string;
  category: ActivityCategory;
  tone: "info" | "warning" | "alert";
  by: string | null;
  /** Where a change made outside Hearth was made: "in Home Assistant", or "at the device". */
  via?: string | null;
  /** Where the change was made, when known; shown in place of `via`. */
  source?: ActivitySource | null;
  /** The icon picked on the device's tile, when one was. */
  icon?: TileIcon;
  /** A doorbell ring's picture from its camera, when one was kept. */
  picture?: string;
  /** Every device in a line that tells of several changing together, such as two lights turned on as one. */
  deviceIds?: string[];
  /** Each device in such a line and when it changed, newest first. */
  members?: { name: string; at: string }[];
  /** The lines a "turned on and off 4 times" line stands for, newest first, shown when it is opened. */
  group?: ActivityEntry[];
}
