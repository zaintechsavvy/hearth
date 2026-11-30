import "server-only";
import { and, eq, inArray } from "drizzle-orm";
import { db } from "@/lib/db";
import { fanTimer } from "@/lib/db/schema";
import type { DeviceCommand } from "@/lib/devices/types";

/**
 * Keeps when a fan timer Hearth started ends, in Hearth's own database: a dashboard never adds entities to Home
 * Assistant. A new timer replaces the last one; stopping it, running the fan without one, or choosing a fan mode
 * forgets it.
 */
export async function noteFanTimer(homeId: string, deviceId: string, command: DeviceCommand) {
  if (command.type !== "thermostatFanTimer" && command.type !== "thermostatFan") return;
  if (command.type === "thermostatFanTimer" && command.minutes) {
    const startedAt = new Date();
    const endsAt = new Date(startedAt.getTime() + command.minutes * 60_000);
    await db.insert(fanTimer).values({ userId: homeId, deviceId, startedAt, endsAt })
      .onConflictDoUpdate({ target: [fanTimer.userId, fanTimer.deviceId], set: { startedAt, endsAt } });
    return;
  }
  await db.delete(fanTimer).where(and(eq(fanTimer.userId, homeId), eq(fanTimer.deviceId, deviceId)));
}

export const fanTimersFor = (homeId: string) =>
  db.select({ deviceId: fanTimer.deviceId, startedAt: fanTimer.startedAt, endsAt: fanTimer.endsAt }).from(fanTimer).where(eq(fanTimer.userId, homeId));

export async function forgetFanTimers(homeId: string, deviceIds: string[]) {
  if (deviceIds.length) await db.delete(fanTimer).where(and(eq(fanTimer.userId, homeId), inArray(fanTimer.deviceId, deviceIds)));
}
