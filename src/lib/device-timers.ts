import "server-only";
import { z } from "zod";
import { authed, OK, type ActionResult } from "@/lib/action-helpers";
import { readableError, runCommand } from "@/lib/home";
import { guestCanReach } from "@/lib/household";
import { isServerless } from "@/lib/setup-check";

const registry = globalThis as unknown as { hearthDeviceTimers?: Map<string, ReturnType<typeof setTimeout>> };
const timers = registry.hearthDeviceTimers ??= new Map();

const timed = z.object({ deviceId: z.string().min(1).max(300), on: z.boolean(), seconds: z.number().int().min(1).max(12 * 3600) });

/**
 * Switches a device on or off once `seconds` pass, for "run the fan for 10 minutes". Timers live in memory like an
 * automation's wait, so a server restart drops them; a new one for the same device replaces the last.
 */
export function scheduleSwitch(homeId: string, deviceId: string, on: boolean, seconds: number) {
  const key = `${homeId}:${deviceId}`;
  clearTimeout(timers.get(key));
  timers.set(key, setTimeout(() => {
    timers.delete(key);
    runCommand(homeId, deviceId, { type: "power", on }, "a timer").catch(error => console.warn(`[hearth] timer for ${deviceId} failed: ${readableError(error)}`));
  }, seconds * 1000));
}

export async function switchLater(deviceId: string, on: boolean, seconds: number): Promise<ActionResult> {
  const parsed = timed.safeParse({ deviceId, on, seconds });
  if (!parsed.success) return { ok: false, error: "That timer is not valid." };
  if (isServerless()) return { ok: false, error: "This Hearth has no server that stays on to end the timer." };
  return authed(async (homeId, access) => {
    if (!(await guestCanReach(access, parsed.data.deviceId))) return { ok: false, error: "Guests cannot do that." };
    scheduleSwitch(homeId, parsed.data.deviceId, parsed.data.on, parsed.data.seconds);
    return OK;
  }, "guest");
}
