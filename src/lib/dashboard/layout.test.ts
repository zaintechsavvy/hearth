import { describe, expect, it } from "vitest";
import type { Device } from "@/lib/devices/types";
import { canDismiss, createTile, homeKitCameraId, homeKitTwin, moveTile, orphanIntegrationIds, orphanTiles, removeTile, resolveLayout, suggestedTiles, tileNames, withoutOrphanTiles, type SavedTile, type TileSource } from "./layout";

const sources: TileSource[] = [
  { id: "a:light", kind: "light", adjustable: true },
  { id: "a:thermo", kind: "thermostat" },
  { id: "a:plug", kind: "switch" },
  { id: "camera:1", kind: "camera" },
  { id: "a:thermo2", kind: "thermostat" },
  { id: "a:battery", kind: "sensor", hidden: true },
];

describe("resolveLayout", () => {
  it("holds only what was placed, never adding new devices", () => {
    expect(resolveLayout([], sources)).toEqual([]);
    const weather = createTile("weather");
    expect(resolveLayout([weather], sources)).toEqual([weather]);
  });

  it("turns older saved entries into linked tiles and drops hidden ones", () => {
    expect(resolveLayout([
      { id: "a:plug", size: "1x1", color: "rose" },
      { id: "a:light", size: "2x2", hidden: true },
      { id: "gone", size: "1x1" },
    ], sources)).toEqual([{ id: "a:plug", kind: "switch", link: "a:plug", size: "1x1", color: "rose", icon: undefined }]);
  });

  it("keeps placeholders and fixes sizes a kind cannot use", () => {
    const lock = { id: "t1", kind: "lock" as const, link: null, size: "4x3" as const, label: "Front door" };
    expect(resolveLayout([lock], sources)).toEqual([{ ...lock, size: "2x1" }]);
  });
});

describe("suggestedTiles", () => {
  it("suggests what is worth showing, thermostats first, the first one wide", () => {
    const tiles = suggestedTiles(sources);
    expect(tiles.map(tile => [tile.link, tile.size])).toEqual([
      ["a:thermo", "4x2"],
      ["a:thermo2", "2x2"],
      ["a:light", "1x2"],
      ["a:plug", "1x1"],
      ["camera:1", "4x3"],
    ]);
    expect(new Set(tiles.map(tile => tile.id)).size).toBe(tiles.length);
  });
});

describe("editing", () => {
  it("moves and removes tiles", () => {
    const [a, b, c] = ["light", "switch", "fan"].map(kind => createTile(kind as "light"));
    expect(moveTile([a, b, c], c.id, a.id).map(tile => tile.id)).toEqual([c.id, a.id, b.id]);
    expect(removeTile([a, b, c], b.id)).toEqual([a, c]);
  });
});

describe("withoutOrphanTiles", () => {
  it("drops tiles of a removed connection and keeps everything else", () => {
    const saved: SavedTile[] = [
      { id: "t1", kind: "light", link: "gone:light.desk", size: "1x1" },
      { id: "t2", kind: "lock", link: "ha:lock.front", size: "2x1" },
      { id: "t3", kind: "camera", link: "camera:42", size: "2x2" },
      { id: "t4", kind: "scene", link: "scene:evening", size: "2x1" },
      { id: "t5", kind: "clock", link: null, size: "2x1" },
      { id: "t6", kind: "camera", link: "homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C", size: "4x3" },
      { id: "gone:switch.tv", size: "1x1" },
    ];
    expect(withoutOrphanTiles(saved, new Set(["ha"])).map(tile => tile.id)).toEqual(["t2", "t3", "t4", "t5", "t6"]);
    expect(orphanTiles(saved, new Set(["ha"])).map(tile => tile.id)).toEqual(["t1", "gone:switch.tv"]);
    expect(orphanIntegrationIds(saved, new Set(["ha"]))).toEqual(new Set(["gone"]));
  });
});

describe("homeKitCameraId", () => {
  it("is the id in an Apple Home tile's link, without the name it carries", () => {
    expect(homeKitCameraId("homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Porch&room=Front")).toBe("6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C");
    expect(homeKitCameraId("homekit:sample-garden")).toBe("sample-garden");
    expect(homeKitCameraId("homekit:?name=Porch")).toBeNull();
    expect(homeKitCameraId("camera:abc")).toBeNull();
    expect(homeKitCameraId(null)).toBeNull();
  });
});

describe("homeKitTwin", () => {
  const light = (id: string, name: string, room: string | null, more: Partial<Device> = {}) => ({ kind: "light", id, integrationId: "ha", name, room, available: true, on: false, dimmable: false, brightness: 0, supportsColor: false, color: null, colorMode: null, temperatureRange: null, temperature: null, ...more }) as Device;
  const link = "homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:1A2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Hue%20lamp%202&room=Den&home=Home";
  const lamp = light("ha:light.lamp", "Hue lamp 2", "Den");

  it("is the one device of a like kind with the accessory's name in its room, by the integration's names or Hearth's", () => {
    expect(homeKitTwin(link, "light", [lamp, light("ha:light.other", "Hue lamp 2", "Kitchen")])).toBe(lamp);
    expect(homeKitTwin(link, "switch", [lamp])).toBe(lamp);
    const renamed = light("ha:light.lamp", "Reading lamp", "Study", { sourceName: "hue lamp 2", sourceRoom: "Den" });
    expect(homeKitTwin(link, "light", [renamed])).toBe(renamed);
  });

  it("is none when the match is not clear", () => {
    expect(homeKitTwin(link, "light", [lamp, light("ha:light.lamp_b", "Hue lamp 2", "Den")])).toBeUndefined();
    expect(homeKitTwin(link, "light", [light("ha:light.lamp", "Hue lamp 2", null)])).toBeUndefined();
    expect(homeKitTwin(link, "lock", [lamp])).toBeUndefined();
    expect(homeKitTwin(link, "light", [{ ...lamp, auxiliary: true }])).toBeUndefined();
    expect(homeKitTwin("homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Hue%20lamp%202&room=Den", "light", [lamp])).toBeUndefined();
  });

  it("takes the service's name for an accessory with several", () => {
    const strip = `homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:1A2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Strip&service=Strip%20outlet%201&type=47&room=Den`;
    const outlet = light("ha:light.strip_1", "Strip outlet 1", "Den");
    expect(homeKitTwin(strip, "switch", [lamp, outlet])).toBe(outlet);
  });

  it("gives its Apple Home tile's name to the twin, unless another tile names that device otherwise", () => {
    const page = (...layout: SavedTile[]) => ({ layout });
    expect(tileNames([page({ id: "t1", kind: "light", link, size: "2x1", label: "Reading lamp" })], [lamp])).toEqual(new Map([[lamp.id, "Reading lamp"]]));
    expect(tileNames([page({ id: "t1", kind: "light", link, size: "2x1", label: "Reading lamp" }, { id: "t2", kind: "light", link: lamp.id, size: "2x1", label: "Desk lamp" })], [lamp])).toEqual(new Map());
  });
});

describe("canDismiss", () => {
  const pages = [
    { id: "home", name: "Home", layout: [{ id: "a:light", size: "2x1" }] as SavedTile[] },
    { id: "cams", name: "Cameras", layout: [{ id: "t1", kind: "camera", link: "homekit:ABC?name=Porch", size: "4x3" }, { id: "t2", kind: "camera", link: "camera:1", size: "4x3" }] as SavedTile[] },
  ];

  it("allows only Apple Home camera tiles on any page", () => {
    expect(canDismiss(pages, "t1")).toBe(true);
    expect(canDismiss(pages, "t2")).toBe(false);
    expect(canDismiss(pages, "a:light")).toBe(false);
    expect(canDismiss(pages, "gone")).toBe(false);
    expect(canDismiss(pages, 1)).toBe(false);
  });
});
