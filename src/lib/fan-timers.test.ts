import { beforeAll, describe, expect, it } from "vitest";

process.env.NEXT_PHASE = "phase-production-build";
const { db, runMigrations } = await import("@/lib/db");
const { user } = await import("@/lib/db/schema");
const { fanTimersFor, forgetFanTimers, noteFanTimer } = await import("./fan-timers");

const home = "home-fan-timers";
const hall = "ha:climate.hall";

beforeAll(async () => {
  await runMigrations();
  await db.insert(user).values({ id: home, name: "Owner", email: "fan-timers@example.com", emailVerified: true, createdAt: new Date(), updatedAt: new Date() });
});

describe("the fan timers Hearth keeps", () => {
  it("keeps a timer's end, a new timer replacing the last", async () => {
    await noteFanTimer(home, hall, { type: "thermostatFanTimer", minutes: 30 });
    await noteFanTimer(home, hall, { type: "thermostatFanTimer", minutes: 120 });
    const [timer, ...rest] = await fanTimersFor(home);
    expect(rest).toEqual([]);
    expect(timer.deviceId).toBe(hall);
    expect(timer.endsAt.getTime() - timer.startedAt.getTime()).toBe(120 * 60_000);
  });

  it("forgets it when the fan is stopped, run without a timer, or set to a mode", async () => {
    for (const command of [{ type: "thermostatFanTimer", minutes: 0 }, { type: "thermostatFanTimer", minutes: null }, { type: "thermostatFan", mode: "low" }] as const) {
      await noteFanTimer(home, hall, { type: "thermostatFanTimer", minutes: 10 });
      await noteFanTimer(home, hall, command);
      expect(await fanTimersFor(home)).toEqual([]);
    }
  });

  it("ignores other commands, and forgets the timers it is told are over", async () => {
    await noteFanTimer(home, hall, { type: "thermostatFanTimer", minutes: 10 });
    await noteFanTimer(home, hall, { type: "targetTemperature", value: 21 });
    expect(await fanTimersFor(home)).toHaveLength(1);
    await forgetFanTimers(home, [hall]);
    expect(await fanTimersFor(home)).toEqual([]);
  });
});
