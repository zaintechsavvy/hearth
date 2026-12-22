import { describe, expect, it } from "vitest";
import type { TileConfig } from "./layout";
import { frozenPhone, phoneSize, phoneSpan, phoneTiles, resizeTile } from "./phone";

const tile = (id: string, kind: TileConfig["kind"], size: TileConfig["size"], at?: TileConfig["at"]): TileConfig => ({ id, kind, link: null, size, at });

describe("phone layout", () => {
  it("widens small tiles to sizes their kind allows", () => {
    expect(phoneSize(tile("a", "switch", "1x1"))).toBe("2x1");
    expect(phoneSize(tile("a", "light", "1x2"))).toBe("2x2");
    expect(phoneSize(tile("a", "notes", "2x3"))).toBe("4x3");
    expect(phoneSize(tile("a", "activity", "2x3"))).toBe("2x3");
    expect(phoneSize(tile("a", "alarm", "2x3"))).toBe("2x3");
    expect(phoneSize(tile("a", "lock", "2x2"))).toBe("2x2");
  });

  it("gives cameras and thermostats the full width, keeping a thermostat's dial only where it was chosen", () => {
    expect(phoneSize(tile("a", "camera", "3x3"))).toBe("4x2");
    expect(phoneSize(tile("a", "thermostat", "2x2"))).toBe("4x2");
    expect(phoneSize(tile("a", "thermostat", "4x2"))).toBe("4x2");
    expect(phoneSize(tile("a", "thermostat", "3x3"))).toBe("4x3");
  });

  it("stretches list tiles across the screen at their own height", () => {
    expect(phoneSpan(tile("a", "activity", "2x3"))).toEqual({ columns: 4, rows: 3 });
    expect(phoneSpan(tile("a", "reminders", "2x2"))).toEqual({ columns: 4, rows: 2 });
    expect(phoneSpan(tile("a", "lock", "2x2"))).toEqual({ columns: 2, rows: 2 });
    expect(phoneSpan(tile("a", "light", "2x1"))).toEqual({ columns: 4, rows: 1 });
    expect(phoneSpan({ ...tile("a", "media_player", "4x2"), options: { variant: "upnext" } })).toEqual({ columns: 4, rows: 4 });
    expect(phoneSpan(tile("a", "thermostat", "4x3"))).toEqual({ columns: 4, rows: 2 });
    expect(phoneSpan(tile("a", "thermostat", phoneSize(tile("a", "thermostat", "3x3"))))).toEqual({ columns: 4, rows: 2 });
    expect(phoneSpan(tile("a", "thermostat", "4x2"))).toEqual({ columns: 4, rows: 2 });
    expect(phoneSize(tile("a", "activity", "4x2"))).toBe("2x2");
    expect(phoneSize(tile("a", "sensor", "2x2"))).toBe("4x2");
  });

  it("keeps the four-column reading order and leaves the saved tiles alone", () => {
    const saved = [tile("late", "switch", "1x1", { 4: { column: 0, row: 3 } }), tile("early", "lock", "2x2", { 4: { column: 2, row: 0 } })];
    const copy = structuredClone(saved);
    expect(phoneTiles(saved).map(item => [item.id, item.size, item.at])).toEqual([["early", "2x2", undefined], ["late", "2x1", undefined]]);
    expect(saved).toEqual(copy);
  });

  it("draws the template picked on a phone, and works one out when that template is not one its kind has", () => {
    const picked = { ...tile("a", "media_player", "4x2"), options: { variant: "upnext" as const }, phone: { size: "4x1" as const, variant: "recent" as const } };
    expect(phoneTiles([picked]).map(item => [item.size, item.options?.variant])).toEqual([["4x1", "recent"]]);
    expect(phoneSize({ ...tile("a", "switch", "1x1"), phone: { size: "1x1" } })).toBe("1x1");
    expect(phoneSize({ ...tile("a", "camera", "4x3"), phone: { size: "2x2" } })).toBe("2x2");
    expect(phoneSize({ ...tile("a", "switch", "1x1"), phone: { size: "4x4" } })).toBe("2x1");
  });

  it("keeps the phone's template when the shared size changes", () => {
    expect(resizeTile(tile("a", "switch", "1x1"), { size: "2x2", label: "Large" }, false)).toEqual({ phone: { size: "2x1" }, size: "2x2" });
    expect(resizeTile({ ...tile("a", "switch", "1x1"), phone: { size: "1x1" } }, { size: "2x2", label: "Large" }, false)).toEqual({ phone: { size: "1x1" }, size: "2x2" });
    expect(resizeTile({ ...tile("a", "media_player", "4x2"), options: { variant: "upnext" } }, { size: "4x1", label: "Bar" }, false))
      .toEqual({ phone: { size: "4x2", variant: "upnext" }, size: "4x1", options: { variant: undefined } });
    expect(frozenPhone(tile("a", "switch", "4x4"))).toBeUndefined();
  });

  it("changes only the phone's template when picked on a phone", () => {
    expect(resizeTile(tile("a", "switch", "1x1"), { size: "2x2", label: "Large" }, true)).toEqual({ phone: { size: "2x2", variant: undefined } });
  });
});
