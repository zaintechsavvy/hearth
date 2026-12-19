import "server-only";
import { and, eq, gte } from "drizzle-orm";
import { z } from "zod";
import type { Change } from "@/lib/activity-diff";
import { appleHomeKey, appleHomeTile, homeKitTwin } from "@/lib/dashboard/apple-home";
import { db } from "@/lib/db";
import { activity } from "@/lib/db/schema";
import type { HomeAccess } from "@/lib/household";
import { homeHardware, loadHome } from "@/lib/home";

/** Several phones see the same change; one seen again this soon is the same change. */
const SAME_CHANGE_MS = 20_000;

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
 * Writes a change the Hearth app saw on an Apple Home device, which the server cannot see, to Activity, once however
 * many phones report it. A device with a twin in a connection is left to the twin's own Activity, and one whose tile
 * is kept out of Activity is not written down.
 */
export async function recordAppleHome(home: Pick<HomeAccess, "homeId" | "user">, body: unknown, now = new Date()): Promise<AppleHomeReport> {
  const parsed = reportSchema.safeParse(body);
  const key = parsed.success ? appleHomeKey(parsed.data.link) : null;
  const change = parsed.success ? changeOf(parsed.data.kind, parsed.data.state) : null;
  if (!parsed.success || !key || !change) return { ok: false, error: "That is not a change Hearth can show." };
  const { link, kind, name, room, mine } = parsed.data;

  const snapshot = await loadHome(home.homeId);
  const tile = appleHomeTile(snapshot.pages, link);
  if (tile?.options?.quiet || (tile && snapshot.twins[tile.id])) return { ok: true, recorded: false };
  if (tile?.options?.twin === undefined) {
    const hardware = link.includes("serial=") ? await homeHardware(home.homeId) : [];
    if (homeKitTwin({ link, kind: KINDS[kind] }, snapshot.devices, hardware)) return { ok: true, recorded: false };
  }

  const since = new Date(now.getTime() - SAME_CHANGE_MS);
  const by = mine ? home.user.name.split(" ")[0] : null;
  const [seen] = await db.select({ id: activity.id, by: activity.by }).from(activity)
    .where(and(eq(activity.userId, home.homeId), eq(activity.deviceId, key), eq(activity.what, change.what), gte(activity.at, since))).limit(1);
  if (seen) {
    // Another phone may have told it first; the phone that made the change knows who did.
    if (by && !seen.by) await db.update(activity).set({ by }).where(eq(activity.id, seen.id));
    return { ok: true, recorded: false };
  }
  const inserted = await db.insert(activity).values({
    userId: home.homeId, at: now, deviceId: key, name: tile?.label?.trim() || name, room: room || null, ...change,
    by, dedupe: `apple|${key}|${change.what}|${Math.floor(now.getTime() / SAME_CHANGE_MS)}`,
  }).onConflictDoNothing().returning({ id: activity.id });
  return { ok: true, recorded: inserted.length > 0 };
}
