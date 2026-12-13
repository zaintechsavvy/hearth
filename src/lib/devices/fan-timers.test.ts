import { describe, expect, it } from "vitest";
import { withFanTimers } from "./fan-timers";
import type { Device, ThermostatDevice } from "./types";

const now = Date.parse("2026-11-28T12:00:00Z");
const at = (minutes: number) => new Date(now + minutes * 60_000);
const hall = { id: "ha:climate.hall", kind: "thermostat", fanMode: "on", fanModes: ["auto", "on"], fanTimer: "scripted", fanUntil: null } as unknown as ThermostatDevice;

describe("Hearth's own fan timers", () => {
  it("shows when a running timer turns the fan back", () => {
    const { devices, ended } = withFanTimers([hall], [{ deviceId: hall.id, startedAt: at(-5), endsAt: at(25) }], now);
    expect(devices[0]).toMatchObject({ fanUntil: "2026-11-28T12:25:00.000Z" });
    expect(ended).toEqual([]);
  });

  it("forgets a timer that is past its end", () => {
    const { devices, ended } = withFanTimers([hall], [{ deviceId: hall.id, startedAt: at(-40), endsAt: at(-10) }], now);
    expect(devices[0]).toMatchObject({ fanUntil: null });
    expect(ended).toEqual([hall.id]);
  });

  it("forgets a timer whose fan was turned back, and shows one whose fan has yet to report on running", () => {
    const off = { ...hall, fanMode: "auto" };
    expect(withFanTimers([off], [{ deviceId: hall.id, startedAt: at(-5), endsAt: at(25) }], now)).toMatchObject({ devices: [{ fanMode: "auto", fanUntil: null }], ended: [hall.id] });
    expect(withFanTimers([off], [{ deviceId: hall.id, startedAt: at(-0.2), endsAt: at(10) }], now)).toMatchObject({ devices: [{ fanMode: "on", fanUntil: "2026-11-28T12:10:00.000Z" }], ended: [] });
  });

  it("shows a Nest timer's end when Nest reports its fan on without one", () => {
    const nest = { ...hall, fanTimer: "native", fanModes: ["on", "off"] } as ThermostatDevice;
    const { devices, ended } = withFanTimers([nest], [{ deviceId: hall.id, startedAt: at(-1), endsAt: at(9) }], now);
    expect(devices[0]).toMatchObject({ fanMode: "on", fanUntil: "2026-11-28T12:09:00.000Z" });
    expect(ended).toEqual([]);
    expect(withFanTimers([{ ...nest, fanMode: "off" }], [{ deviceId: hall.id, startedAt: at(-10), endsAt: at(0.5) }], now)).toMatchObject({ devices: [{ fanMode: "off" }], ended: [hall.id] });
  });

  it("leaves Nest's own timer as it reports it, and devices without a timer alone", () => {
    const nest = { ...hall, fanTimer: "native", fanUntil: "2026-11-28T12:10:00.000Z" } as ThermostatDevice;
    const lamp = { id: "ha:light.lamp", kind: "light" } as Device;
    const { devices, ended } = withFanTimers([nest, lamp], [{ deviceId: hall.id, startedAt: at(-5), endsAt: at(55) }], now);
    expect(devices).toEqual([nest, lamp]);
    expect(ended).toEqual([]);
  });

  it("keeps a timer for a thermostat that is missing from this look", () => {
    expect(withFanTimers([], [{ deviceId: hall.id, startedAt: at(-5), endsAt: at(25) }], now).ended).toEqual([]);
  });
});
