import "server-only";
import { and, eq, inArray } from "drizzle-orm";
import { apnsConfig, isGone, liveActivityPayload, sendApns } from "@/lib/apns";
import { db } from "@/lib/db";
import { homeWatch, liveActivity, type LiveActivityState } from "@/lib/db/schema";
import type { Device } from "@/lib/devices/types";
import { monitorRunning } from "@/lib/monitor/monitor";

const COVER_TEXT: Record<string, string> = { open: "Open", closed: "Closed", opening: "Opening", closing: "Closing", stopped: "Stopped" };

/** How long a pushed state is trusted before the widget shows it as last seen; matches the app's for activities the server keeps. */
export const PUSHED_STALE_MS = 60 * 60_000;
/** How long a closed garage stays on the Lock Screen, as when the app ends it. */
const CLOSED_SHOWN_MS = 10_000;

/** How recently Home Assistant must have called the state webhook for a serverless host to count as pushing. */
const HOOK_FRESH_MS = 7 * 86_400_000;

/**
 * What this server pushes to the app on its own: Live Activity updates and alerts on change, once it has an Apple key and
 * hears about changes, from its monitor or Home Assistant's webhook; doors left open only with a monitor keeping time.
 */
export async function serverPush(homeId: string, now = Date.now()) {
  if (!apnsConfig()) return { push: false, leftOpen: false };
  if (monitorRunning()) return { push: true, leftOpen: true };
  const watch = await db.query.homeWatch.findFirst({ where: eq(homeWatch.userId, homeId), columns: { hookedAt: true } });
  return { push: Boolean(watch?.hookedAt && now - watch.hookedAt.getTime() < HOOK_FRESH_MS), leftOpen: false };
}

/** A garage door's words, as the app's `Device.state.text` writes them. */
export function garageText(device: Device) {
  if (!device.available) return "Not responding";
  if (device.kind !== "cover") return null;
  const moving = device.state === "opening" || device.state === "closing";
  if (device.position !== null && device.position > 0 && device.position < 100 && !moving) return `${device.position}% open`;
  return COVER_TEXT[device.state] ?? "Unknown";
}

export interface ActivityStep {
  event: "update" | "end";
  state: LiveActivityState;
}

/** What a garage's Live Activity should be told now that the door is `device`, or null when it already shows that. */
export function garageStep(shown: LiveActivityState | null, device: Device, now: Date): ActivityStep | null {
  const text = garageText(device);
  if (!text || device.kind !== "cover" || shown?.state === text) return null;
  const moving = device.state === "opening" || device.state === "closing";
  return { event: device.state === "closed" ? "end" : "update", state: { state: text, since: now.toISOString(), moving } };
}

/**
 * Tells each garage Live Activity in the home what its door is doing now, through APNs, and forgets the ones that ended
 * or that APNs no longer knows. Does nothing without an Apple key, when the app keeps its activities itself.
 */
export async function syncLiveActivities(homeId: string, devices: Device[], now = new Date()) {
  const config = apnsConfig();
  if (!config || devices.length === 0) return 0;
  const byId = new Map(devices.map(device => [device.id, device]));
  const rows = await db.select().from(liveActivity).where(and(eq(liveActivity.homeId, homeId), eq(liveActivity.kind, "garage"), inArray(liveActivity.deviceId, [...byId.keys()])));
  let sent = 0;
  await Promise.all(rows.map(async row => {
    const step = garageStep(row.shown, byId.get(row.deviceId)!, now);
    if (!step) return;
    const payload = liveActivityPayload(step.event, step.state, { now, staleAt: new Date(now.getTime() + PUSHED_STALE_MS), dismissAt: new Date(now.getTime() + CLOSED_SHOWN_MS) });
    const result = await sendApns(config, { token: row.token, environment: row.environment, type: "liveactivity", payload });
    if (isGone(result) || (result.status === 200 && step.event === "end")) await db.delete(liveActivity).where(eq(liveActivity.activityId, row.activityId));
    else if (result.status === 200) await db.update(liveActivity).set({ shown: step.state }).where(eq(liveActivity.activityId, row.activityId));
    else console.error(`APNs refused a Live Activity update: ${result.status} ${result.reason ?? ""}`);
    if (result.status === 200) sent += 1;
  }));
  return sent;
}
