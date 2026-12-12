import { describe, expect, it } from "vitest";
import type { Device } from "@/lib/devices/types";
import { hiddenNow, inState, shownNow, statesOf } from "./conditions";
import type { TileConfig } from "./layout";

const base = { integrationId: "ha", name: "Thing", room: null, available: true };
const lamp: Device = { ...base, id: "ha:lamp", kind: "switch", on: true };
const door: Device = { ...base, id: "ha:door", kind: "binary_sensor", sensorClass: "door", active: false };
const motion: Device = { ...base, id: "ha:motion", kind: "binary_sensor", sensorClass: "motion", active: true };
const lock: Device = { ...base, id: "ha:lock", kind: "lock", state: "open" };
const garage: Device = { ...base, id: "ha:garage", kind: "cover", coverClass: "garage", state: "opening", position: null, canStop: true, canSetPosition: false };
const heat: Device = { ...base, id: "ha:heat", kind: "sensor", sensorClass: "temperature", value: 21.5, unit: "°C" };
const devices = new Map([lamp, door, motion, lock, garage, heat].map(device => [device.id, device]));
const deviceOf = (id: string) => devices.get(id);
const tile = (id: string, when?: TileConfig["when"]): TileConfig => ({ id, kind: "clock", link: null, size: "2x1", when });

describe("tile conditions", () => {
  it("offers the states that make sense for each device", () => {
    expect(statesOf(lamp)).toEqual(["on", "off"]);
    expect(statesOf(door)).toEqual(["open", "closed"]);
    expect(statesOf(motion)).toEqual(["on", "off"]);
    expect(statesOf(lock)).toEqual(["locked", "unlocked"]);
    expect(statesOf(heat)).toEqual(["above", "below"]);
    expect(statesOf({ ...base, id: "ha:p", kind: "person", home: true, place: null, picture: null, since: null, battery: null })).toEqual([]);
  });

  it("reads each state from the device as it is now", () => {
    expect(inState(lamp, "on")).toBe(true);
    expect(inState(lamp, "off")).toBe(false);
    expect(inState(door, "closed")).toBe(true);
    expect(inState(motion, "on")).toBe(true);
    expect(inState(lock, "unlocked")).toBe(true);
    expect(inState(lock, "locked")).toBe(false);
    expect(inState(garage, "open")).toBe(true);
    expect(inState(garage, "closed")).toBe(false);
    expect(inState(heat, "above", 21)).toBe(true);
    expect(inState(heat, "below", 21)).toBe(false);
    expect(inState(heat, "above")).toBe(false);
  });

  it("holds no state for a device that is offline, or one that does not have it", () => {
    expect(inState({ ...lamp, available: false }, "off")).toBe(false);
    expect(inState(lamp, "locked")).toBe(false);
    expect(inState({ ...heat, value: null }, "below", 30)).toBe(false);
  });

  it("shows a tile only while its device rule and screen both hold", () => {
    expect(shownNow(undefined, deviceOf, "phone")).toBe(true);
    expect(shownNow({ screen: "wall" }, deviceOf, "wall")).toBe(true);
    expect(shownNow({ screen: "wall" }, deviceOf, "tablet")).toBe(false);
    expect(shownNow({ device: { id: "ha:door", is: "open" } }, deviceOf, "phone")).toBe(false);
    expect(shownNow({ device: { id: "ha:gone", is: "on" } }, deviceOf, "phone")).toBe(false);
    expect(shownNow({ device: { id: "ha:lamp", is: "on" }, screen: "phone" }, deviceOf, "phone")).toBe(true);
    expect(shownNow({ device: { id: "ha:lamp", is: "on" }, screen: "phone" }, deviceOf, "wall")).toBe(false);
  });

  it("lists the tiles hidden right now", () => {
    const tiles = [tile("always"), tile("door", { device: { id: "ha:door", is: "open" } }), tile("warm", { device: { id: "ha:heat", is: "above", value: 20 } })];
    expect([...hiddenNow(tiles, deviceOf, "tablet")]).toEqual(["door"]);
  });
});
