import "server-only";
import { randomUUID } from "node:crypto";
import { and, eq } from "drizzle-orm";
import { z } from "zod";
import { authed, OK, type ActionResult } from "@/lib/action-helpers";
import { db } from "@/lib/db";
import { deviceTimer } from "@/lib/db/schema";
import { readableError, runCommand } from "@/lib/home";
import { guestCanReach } from "@/lib/household";
import { publishLater, QSTASH_ENV, qstashConfig, type QStashConfig } from "@/lib/qstash";
import { isServerless } from "@/lib/setup-check";

const registry = globalThis as unknown as { hearthDeviceTimers?: Map<string, ReturnType<typeof setTimeout>> };
const timers = registry.hearthDeviceTimers ??= new Map();

const timed = z.object({ deviceId: z.string().min(1).max(300), on: z.boolean(), seconds: z.number().int().min(1).max(12 * 3600) });

export const firing = z.object({ homeId: z.string().min(1), deviceId: z.string().min(1).max(300), on: z.boolean(), timerId: z.string().min(1) });
export type Firing = z.infer<typeof firing>;

const switchNow = (homeId: string, deviceId: string, on: boolean) =>
  runCommand(homeId, deviceId, { type: "power", on }, "a timer").catch(error => console.warn(`[hearth] timer for ${deviceId} failed: ${readableError(error)}`));

/**
 * Switches a device on or off once `seconds` pass, for "run the fan for 10 minutes". Timers live in memory like an
 * automation's wait, so a server restart drops them; a new one for the same device replaces the last.
 */
export function scheduleSwitch(homeId: string, deviceId: string, on: boolean, seconds: number) {
  const key = `${homeId}:${deviceId}`;
  clearTimeout(timers.get(key));
  timers.set(key, setTimeout(() => {
    timers.delete(key);
    void switchNow(homeId, deviceId, on);
  }, seconds * 1000));
}

/** Where QStash calls back: the public address sign in uses. */
export function timerCallbackUrl(env: Record<string, string | undefined> = process.env) {
  const base = env.BETTER_AUTH_URL || (env.VERCEL_PROJECT_PRODUCTION_URL ? `https://${env.VERCEL_PROJECT_PRODUCTION_URL}` : null);
  return base ? new URL("/api/timers/fire", base).href : null;
}

/**
 * For a serverless host, where nothing is running when the time comes: QStash calls back instead, and only the
 * device's latest timer switches it.
 */
export async function scheduleHostedSwitch(config: QStashConfig, url: string, homeId: string, deviceId: string, on: boolean, seconds: number) {
  const timerId = randomUUID();
  await db.insert(deviceTimer).values({ userId: homeId, deviceId, timerId })
    .onConflictDoUpdate({ target: [deviceTimer.userId, deviceTimer.deviceId], set: { timerId } });
  await publishLater(config, url, { homeId, deviceId, on, timerId } satisfies Firing, seconds);
}

/** Runs a hosted timer once, unless a newer one for the device replaced it. */
export async function fireHostedSwitch({ homeId, deviceId, on, timerId }: Firing) {
  const claimed = await db.delete(deviceTimer)
    .where(and(eq(deviceTimer.userId, homeId), eq(deviceTimer.deviceId, deviceId), eq(deviceTimer.timerId, timerId)))
    .returning({ timerId: deviceTimer.timerId });
  if (!claimed.length) return false;
  await switchNow(homeId, deviceId, on);
  return true;
}

export async function switchLater(deviceId: string, on: boolean, seconds: number): Promise<ActionResult> {
  const parsed = timed.safeParse({ deviceId, on, seconds });
  if (!parsed.success) return { ok: false, error: "That timer is not valid." };
  const hosted = isServerless() ? qstashConfig() : null;
  const url = timerCallbackUrl();
  if (isServerless() && !(hosted && url)) return { ok: false, error: `This Hearth has no server that stays on to end the timer. Add ${QSTASH_ENV.join(", ")} from Upstash QStash to use timers here.` };
  return authed(async (homeId, access) => {
    if (!(await guestCanReach(access, parsed.data.deviceId))) return { ok: false, error: "Guests cannot do that." };
    if (hosted && url) await scheduleHostedSwitch(hosted, url, homeId, parsed.data.deviceId, parsed.data.on, parsed.data.seconds);
    else scheduleSwitch(homeId, parsed.data.deviceId, parsed.data.on, parsed.data.seconds);
    return OK;
  }, "guest");
}
