import { describe, expect, it } from "vitest";
import type { Device } from "@/lib/devices/types";
import { arrange } from "./placement";
import { spanOf, type TileConfig } from "./layout";
import { fitsHome, TEMPLATES, templateTiles, type TemplateId } from "./templates";

const base = (id: string, name: string, room: string | null = null) => ({ id: `a:${id}`, integrationId: "a", name, room, available: true });
const light = (id: string, dimmable = true): Device => ({ ...base(id, id), kind: "light", on: true, dimmable, brightness: 50, supportsColor: false, color: null, colorMode: null, temperatureRange: null, temperature: null });
const lock = (id: string, name: string): Device => ({ ...base(id, name), kind: "lock", state: "locked" });
const garage: Device = { ...base("garage", "Garage door"), kind: "cover", coverClass: "garage", state: "closed", position: 0, canStop: true, canSetPosition: false };
const door: Device = { ...base("back-door", "Back door"), kind: "binary_sensor", sensorClass: "door", active: false };
const fan: Device = { ...base("fan", "Ceiling fan"), kind: "fan", on: false, adjustable: true, speed: 0 };
const thermostat = { ...base("thermostat", "Living room"), kind: "thermostat", unit: "C", current: 20, target: 21, min: 10, max: 30, step: 0.5, mode: "heat", modes: ["off", "heat"], action: "idle", humidity: null } as Device;
const camera = (id: string): Device => ({ ...base(id, id), kind: "camera", streamable: true });
const battery: Device = { ...base("battery", "Battery"), kind: "sensor", sensorClass: "battery", value: 80, unit: "%" };

const template = (id: TemplateId) => TEMPLATES.find(item => item.id === id)!;
const home = (devices: Device[], cameras: { id: string }[] = [], scenes: { id: string }[] = []) => ({ devices, cameras, scenes });
const byLink = (tiles: TileConfig[], link: string) => tiles.find(tile => tile.link === link);

describe("templateTiles", () => {
  const full = home([lock("back-lock", "Back door"), lock("front-lock", "Front door"), garage, thermostat, light("plain", false), light("dim"), fan, door, camera("porch"), camera("yard"), battery]);

  it("fills the Home template's placed slots with the device that fits each best", () => {
    const tiles = templateTiles(template("home"), full);
    expect(byLink(tiles, "a:front-lock")).toMatchObject({ size: "2x2", at: { 8: { column: 0, row: 0 } } });
    expect(byLink(tiles, "a:thermostat")).toMatchObject({ size: "4x2", at: { 8: { column: 2, row: 0 } } });
    expect(byLink(tiles, "a:garage")).toMatchObject({ size: "2x2", at: { 8: { column: 6, row: 0 } } });
    expect(byLink(tiles, "a:dim")).toMatchObject({ size: "2x2", at: { 8: { column: 1, row: 2 } } });
    expect(tiles.find(tile => tile.kind === "activity")).toMatchObject({ link: null, size: "2x2" });
    expect(tiles.filter(tile => tile.kind === "camera").map(tile => tile.size)).toEqual(["4x2", "4x2"]);
  });

  it("leads the Minimal template with the wide thermostat", () => {
    expect(byLink(templateTiles(template("minimal"), full), "a:thermostat")).toMatchObject({ size: "4x2", at: { 8: { column: 0, row: 0 } } });
  });

  it("links each device once and never suggests hidden ones", () => {
    const links = templateTiles(template("home"), full).flatMap(tile => tile.link ?? []);
    expect(new Set(links).size).toBe(links.length);
    expect(links).not.toContain("a:battery");
  });

  it("falls back to the next best fit, and leaves out what nothing fits", () => {
    const tiles = templateTiles(template("home"), home([lock("back-lock", "Back door"), light("plain", false)]));
    expect(byLink(tiles, "a:back-lock")).toMatchObject({ size: "2x2", at: { 8: { column: 0, row: 0 } } });
    expect(byLink(tiles, "a:plain")?.size).toBe("1x1");
    expect(tiles.some(tile => tile.kind === "thermostat" || tile.kind === "camera")).toBe(false);
    expect(tiles.every(tile => tile.link !== null || tile.kind === "activity")).toBe(true);
  });

  it("never puts a light without a level on a large slider", () => {
    const tiles = templateTiles(template("home"), home([light("plain", false)]));
    expect(tiles.filter(tile => tile.kind === "light").map(tile => tile.size)).toEqual(["1x1"]);
  });

  it("takes Hearth's own cameras and scenes", () => {
    const tiles = templateTiles(template("security"), home([], [{ id: "c1" }], [{ id: "s1" }]));
    expect(byLink(tiles, "camera:c1")).toMatchObject({ kind: "camera", size: "4x2" });
    expect(byLink(templateTiles(template("media"), home([], [], [{ id: "s1" }])), "scene:s1")?.kind).toBe("scene");
  });

  it("lays every template out without overlaps at each grid width", () => {
    for (const item of TEMPLATES) {
      const tiles = templateTiles(item, full);
      for (const columns of [8, 6, 4] as const) {
        const cells = arrange(tiles.map(tile => tile.id), id => spanOf(tiles.find(tile => tile.id === id)!.size), columns, id => tiles.find(tile => tile.id === id)?.at?.[columns]);
        const taken = new Set<string>();
        for (const tile of tiles) {
          const { column, row } = cells.get(tile.id)!, span = spanOf(tile.size);
          for (let r = row; r < row + span.rows; r++) for (let c = column; c < column + Math.min(span.columns, columns); c++) {
            expect(taken.has(`${c}:${r}`)).toBe(false);
            taken.add(`${c}:${r}`);
          }
        }
      }
    }
  });

  it("says a template fits only when it links something of the home's", () => {
    expect(fitsHome(templateTiles(template("home"), home([])))).toBe(false);
    expect(fitsHome(templateTiles(template("minimal"), home([light("dim")])))).toBe(true);
  });
});
