import "server-only";
import { and, eq, gte } from "drizzle-orm";
import { z } from "zod";
import type { Change } from "@/lib/activity-diff";
import type { ActivitySource } from "@/lib/activity-types";
import { appleHomeKey, appleHomeTile, homeKitTwin } from "@/lib/dashboard/apple-home";
import { db } from "@/lib/db";
import { activity } from "@/lib/db/schema";
import type { HomeAccess } from "@/lib/household";
import { homeHardware, loadHome } from "@/lib/home";
import { activityTopic, publish } from "@/lib/live/bus";
import { noteCommand } from "@/lib/monitor/attribution";

/** Several phones see the same change; one seen again this soon is the same change. */
const SAME_CHANGE_MS = 20_000;
/** What the app saw happened to a device in Apple Home. */
const SOURCE: ActivitySource = "apple-home";

/** Each kind of Apple Home device the app reports, as the kind of tile it would have. */
const KINDS = { light: "light", switch: "switch", fan: "fan", lock: "lock", garage: "cover", blind: "cover", door: "binary_sensor" } as const;
type ReportedKind = keyof typeof KINDS;

const reportSchema = z.object({
  link: z.string().startsWith("homekit:").max(300),
  name: z.string().trim().min(1).max(120),
  room: z.string().trim().max(120).nullish(),
  kind: z.enum(Object.keys(KINDS) as [ReportedKind, ...ReportedKind[]]),
  state: z.enum(["on", "off", "locked", "unlocked", "jammed", "open", "closed"]),
  /** This person changed it from the app. */
  mine: z.boolean().optional(),
});

function changeOf(kind: ReportedKind, state: z.infer<typeof reportSchema>["state"]): Change | null {
  switch (kind) {
    case "light":
    case "switch":
    case "fan":
      return state === "on" || state === "off" ? { what: `turned ${state}`, category: "lights", tone: "info" } : null;
    case "lock":
      return state === "locked" ? { what: "locked", category: "doors", tone: "info" }
        : state === "unlocked" ? { what: "unlocked", category: "doors", tone: "warning" }
          : state === "jammed" ? { what: "jammed", category: "doors", tone: "alert" } : null;
    default:
      return state === "open" ? { what: "opened", category: "doors", tone: kind === "garage" ? "warning" : "info" }
        : state === "closed" ? { what: "closed", category: "doors", tone: "info" } : null;
  }
}

export type AppleHomeReport = { ok: true; recorded: boolean } | { ok: false; error: string };

/**
 * Writes a change the Hearth app saw on an Apple Home device to Activity, once however many phones report it. A device
 * with a twin in a connection is written under the twin, so the twin's own line for the change, which a connection that
 * polls may miss, folds into it; a phone that made the change says who did, on whichever line came first. A tile kept
 * out of Activity, or a device muted there, is not written down.
 */
export async function recordAppleHome(home: Pick<HomeAccess, "homeId" | "user">, body: unknown, now = new Date()): Promise<AppleHomeReport> {
  const parsed = reportSchema.safeParse(body);
  const key = parsed.success ? appleHomeKey(parsed.data.link) : null;
  const change = parsed.success ? changeOf(parsed.data.kind, parsed.data.state) : null;
  if (!parsed.success || !key || !change) return { ok: false, error: "That is not a change Hearth can show." };
  const { link, kind, name, room, mine } = parsed.data;

  const snapshot = await loadHome(home.homeId);
  const tile = appleHomeTile(snapshot.pages, link);
  if (tile?.options?.quiet || snapshot.appleQuiet.includes(key)) return { ok: true, recorded: false };
  const by = mine ? home.user.name.split(" ")[0] : null;
  const twin = (tile ? snapshot.twins[tile.id] : undefined) ?? (tile?.options?.twin === undefined
    ? homeKitTwin({ link, kind: KINDS[kind] }, snapshot.devices, /[?&](serial|own)=/.test(link) ? await homeHardware(home.homeId) : [])?.id
    : undefined);
  const deviceId = twin ?? key;

  const since = new Date(now.getTime() - SAME_CHANGE_MS);
  const [seen] = await db.select({ id: activity.id, by: activity.by, source: activity.source }).from(activity)
    .where(and(eq(activity.userId, home.homeId), eq(activity.deviceId, deviceId), eq(activity.what, change.what), gte(activity.at, since))).limit(1);
  if (seen) {
    // Another phone, or the twin's connection, may have told it first; the phone that made the change knows who did.
    const told = { ...(by && !seen.by ? { by } : {}), ...(!seen.source ? { source: SOURCE } : {}) };
    if (Object.keys(told).length) {
      await db.update(activity).set(told).where(eq(activity.id, seen.id));
      publish(activityTopic(home.homeId));
    }
    return { ok: true, recorded: false };
  }
  if (twin && by) noteCommand(home.homeId, twin, by, SOURCE);
  const device = twin ? snapshot.devices.find(item => item.id === twin) : undefined;
  const inserted = await db.insert(activity).values({
    userId: home.homeId, at: now, deviceId, name: tile?.label?.trim() || name, room: room || device?.room || null, ...change,
    by, source: SOURCE, dedupe: `apple|${deviceId}|${change.what}|${Math.floor(now.getTime() / SAME_CHANGE_MS)}`,
  }).onConflictDoNothing().returning({ id: activity.id });
  if (inserted.length) publish(activityTopic(home.homeId));
  return { ok: true, recorded: inserted.length > 0 };
}
