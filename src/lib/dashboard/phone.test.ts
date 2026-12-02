import { describe, expect, it } from "vitest";
import type { TileConfig } from "./layout";
import { phoneSize, phoneTiles } from "./phone";

const tile = (id: string, kind: TileConfig["kind"], size: TileConfig["size"], at?: TileConfig["at"]): TileConfig => ({ id, kind, link: null, size, at });

describe("phone layout", () => {
  it("widens small tiles to sizes their kind allows", () => {
    expect(phoneSize(tile("a", "switch", "1x1"))).toBe("2x1");
    expect(phoneSize(tile("a", "light", "1x2"))).toBe("2x2");
    expect(phoneSize(tile("a", "media_player", "1x1"))).toBe("2x2");
    expect(phoneSize(tile("a", "notes", "2x3"))).toBe("4x3");
    expect(phoneSize(tile("a", "activity", "2x3"))).toBe("2x3");
    expect(phoneSize(tile("a", "alarm", "2x3"))).toBe("2x3");
    expect(phoneSize(tile("a", "lock", "2x2"))).toBe("2x2");
  });

  it("gives cameras the full width and thermostats their dial", () => {
    expect(phoneSize(tile("a", "camera", "3x3"))).toBe("4x2");
    expect(phoneSize(tile("a", "thermostat", "2x2"))).toBe("4x3");
    expect(phoneSize(tile("a", "thermostat", "4x2"))).toBe("4x3");
  });

  it("keeps the four-column reading order and leaves the saved tiles alone", () => {
    const saved = [tile("late", "switch", "1x1", { 4: { column: 0, row: 3 } }), tile("early", "lock", "2x2", { 4: { column: 2, row: 0 } })];
    const copy = structuredClone(saved);
    expect(phoneTiles(saved).map(item => [item.id, item.size, item.at])).toEqual([["early", "2x2", undefined], ["late", "2x1", undefined]]);
    expect(saved).toEqual(copy);
  });
});
