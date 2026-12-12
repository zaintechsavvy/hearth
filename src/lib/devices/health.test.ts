import { describe, expect, it } from "vitest";
import { batteryOf, healthIssues } from "./health";
import type { Device } from "./types";

const base = { integrationId: "ha", name: "Thing", room: null, available: true };
const reading = (id: string, value: number | null, extra: Partial<Device> = {}): Device => ({ ...base, id, kind: "sensor", sensorClass: "battery", value, unit: "%", ...extra } as Device);
const plug = (id: string, extra: Partial<Device> = {}): Device => ({ ...base, id, kind: "switch", on: false, ...extra } as Device);

describe("device health", () => {
  it("reads a battery from a battery reading or from the device itself, never a person's phone", () => {
    expect(batteryOf(reading("a", 12))).toBe(12);
    expect(batteryOf({ ...reading("a", 3.1), unit: "V" } as Device)).toBeNull();
    expect(batteryOf(plug("b", { battery: 40 }))).toBe(40);
    expect(batteryOf({ ...base, id: "c", kind: "person", home: true, place: null, picture: null, since: null, battery: 5 })).toBeNull();
    expect(batteryOf(plug("d"))).toBeNull();
  });

  it("lists offline devices longest gone first, then low batteries emptiest first", () => {
    const issues = healthIssues([
      reading("fine", 80),
      reading("low", 15),
      reading("lower", 4),
      plug("recent", { available: false, changedAt: "2026-12-12T10:00:00Z" }),
      plug("long", { available: false, changedAt: "2026-12-10T10:00:00Z" }),
      plug("unknown", { available: false }),
    ]);
    expect(issues.map(issue => [issue.device.id, issue.problem])).toEqual([
      ["long", "offline"], ["recent", "offline"], ["unknown", "offline"], ["lower", "battery"], ["low", "battery"],
    ]);
    expect(issues[0]).toMatchObject({ since: "2026-12-10T10:00:00Z" });
    expect(issues[3]).toMatchObject({ battery: 4 });
  });

  it("leaves out offline settings entities, and a battery it cannot read now", () => {
    expect(healthIssues([plug("restart", { available: false, auxiliary: true }), reading("gone", 5, { available: false, auxiliary: true }), reading("diag", 9, { auxiliary: true })])
      .map(issue => issue.device.id)).toEqual(["diag"]);
  });

  it("has nothing to say when every device is fine", () => {
    expect(healthIssues([reading("a", 20), plug("b", { battery: 100 })])).toEqual([]);
  });
});
