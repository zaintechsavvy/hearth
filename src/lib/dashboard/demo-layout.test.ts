import { describe, expect, it } from "vitest";
import { seedDemoHomeDevices } from "@/lib/integrations/demo-simulation";
import { demoTiles } from "./demo-layout";
import { tileSources } from "./sources";

const sources = tileSources({ devices: seedDemoHomeDevices("d"), cameras: [], scenes: [] });

describe("a demo home's tiles", () => {
  it("lead an empty dashboard like the Home template: the front door, a wide thermostat, and the garage", () => {
    const tiles = demoTiles(sources, "d", []);
    expect(tiles.slice(0, 6).map(tile => [tile.kind, tile.size])).toEqual([["lock", "2x2"], ["thermostat", "4x2"], ["cover", "2x2"], ["camera", "4x2"], ["weather", "2x2"], ["media_player", "2x2"]]);
    expect(tiles.some(tile => tile.kind === "sensor" || tile.kind === "person")).toBe(false);
  });

  it("go after what is already there, without the widgets or anything placed", () => {
    const placed = demoTiles(sources, "d", []).find(tile => tile.link === "d:porch")!;
    const tiles = demoTiles(sources, "d", [placed]);
    expect(tiles.some(tile => tile.kind === "weather" || tile.link === "d:porch")).toBe(false);
  });
});
