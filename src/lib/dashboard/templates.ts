import { shownByDefault, type Device } from "@/lib/devices/types";
import { sceneTileId } from "@/lib/scenes/types";
import type { Cell } from "./placement";
import { hasLevel } from "./sources";
import { cameraTileId, newTileId, SIZE_OPTIONS, WIDGET_KINDS, type TileConfig, type TileKind, type TileSize, type WidgetKind } from "./layout";

type Fit = "frontLock" | "lock" | "garage" | "gate" | "door" | "window" | "motion" | "doorbell" | "thermostat" | "light" | "dimmable" | "fan" | "switch" | "camera" | "media" | "alarm" | "scene";

export interface TemplateSlot {
  size: TileSize;
  /** What can fill it, best first. A widget always can; a slot nothing fits is left out. */
  fits: (Fit | WidgetKind)[];
  /** Its cell on the eight-column grid, filled before the rest. Slots without one take the first gap that fits, in order. */
  at?: Cell;
}

export type TemplateId = "home" | "media" | "minimal" | "security";

export interface DashboardTemplate {
  id: TemplateId;
  name: string;
  description: string;
  slots: TemplateSlot[];
}

interface Candidate {
  link: string;
  kind: TileKind;
  device?: Device;
}

interface TemplateHome {
  devices: Device[];
  cameras: { id: string }[];
  scenes: { id: string }[];
}

const FRONT = /front|entry|main|porch/i;
const LEVEL_SIZES = new Set<TileSize>(["1x2", "2x2"]);

const FITS: Record<Fit, (candidate: Candidate) => boolean> = {
  frontLock: ({ device }) => device?.kind === "lock" && FRONT.test(`${device.name} ${device.room ?? ""}`),
  lock: ({ kind }) => kind === "lock",
  garage: ({ device }) => (device?.kind === "cover" && device.coverClass === "garage") || (device?.kind === "binary_sensor" && device.sensorClass === "garage"),
  gate: ({ device }) => device?.kind === "cover" && (device.coverClass === "gate" || device.coverClass === "door"),
  door: ({ device }) => device?.kind === "binary_sensor" && (device.sensorClass === "door" || device.sensorClass === "opening"),
  window: ({ device }) => device?.kind === "binary_sensor" && device.sensorClass === "window",
  motion: ({ device }) => device?.kind === "binary_sensor" && (device.sensorClass === "motion" || device.sensorClass === "occupancy"),
  doorbell: ({ device }) => device?.kind === "event" && device.eventClass === "doorbell",
  thermostat: ({ kind }) => kind === "thermostat",
  light: ({ kind }) => kind === "light",
  dimmable: ({ device }) => device?.kind === "light" && device.dimmable,
  fan: ({ kind }) => kind === "fan",
  switch: ({ kind }) => kind === "switch",
  camera: ({ kind }) => kind === "camera",
  media: ({ kind }) => kind === "media_player",
  alarm: ({ kind }) => kind === "alarm",
  scene: ({ kind }) => kind === "scene",
};

const isWidgetFit = (fit: Fit | WidgetKind): fit is WidgetKind => (WIDGET_KINDS as readonly string[]).includes(fit);

/** A slot's size suits the candidate: its kind has that template, and a slider size has a level to show. */
const suits = ({ kind, device }: Candidate, size: TileSize) =>
  SIZE_OPTIONS[kind].some(option => option.size === size) && !(LEVEL_SIZES.has(size) && (kind === "light" || kind === "fan") && !(device && hasLevel(device)));

const SMALL: Fit[] = ["light", "fan", "switch", "door", "window", "motion", "doorbell", "scene"];
const small = (...first: Fit[]): TemplateSlot => ({ size: "1x1", fits: [...new Set([...first, ...SMALL])] });
const card = (...fits: Fit[]): TemplateSlot => ({ size: "2x1", fits });

export const TEMPLATES: DashboardTemplate[] = [
  {
    id: "home",
    name: "Home",
    description: "Front door, climate, and garage up top, lights in the middle, cameras below",
    slots: [
      { size: "1x1", at: { column: 0, row: 0 }, fits: ["frontLock", "lock", "gate", "door"] },
      { size: "4x2", at: { column: 2, row: 0 }, fits: ["thermostat"] },
      { size: "1x1", at: { column: 7, row: 0 }, fits: ["garage", "gate", "lock", "door"] },
      { size: "2x2", at: { column: 0, row: 2 }, fits: ["dimmable", "fan"] },
      { size: "2x2", at: { column: 6, row: 2 }, fits: ["activity"] },
      small("light"), small("fan"), small("door"), small("light"), small("fan"), small("door", "window"),
      small("light"), small("light"), small("fan"), small("door"), small("light"), small("light"), small("window"), small("motion"),
      { size: "4x2", fits: ["camera"] },
      { size: "4x2", fits: ["camera"] },
    ],
  },
  {
    id: "media",
    name: "Media room",
    description: "The music player front and centre, with climate, lights, and scenes",
    slots: [
      { size: "4x2", at: { column: 0, row: 0 }, fits: ["media"] },
      { size: "2x2", at: { column: 4, row: 0 }, fits: ["thermostat"] },
      { size: "2x2", at: { column: 0, row: 2 }, fits: ["dimmable", "fan"] },
      small("light"), small("light"), small("light"), small("fan"),
      { size: "2x2", fits: ["media", "dimmable", "fan"] },
      card("scene", "light", "switch", "fan"), card("scene", "light", "switch", "fan"),
      card("light", "fan", "switch"), card("light", "fan", "switch"),
    ],
  },
  {
    id: "minimal",
    name: "Minimal",
    description: "A large thermostat, the locks, and a few lights",
    slots: [
      { size: "4x3", at: { column: 0, row: 0 }, fits: ["thermostat"] },
      card("frontLock", "lock", "garage", "gate"), card("lock", "garage", "gate"),
      card("light", "fan"), card("light", "fan"), card("light", "fan", "switch"), card("light", "fan", "switch"),
    ],
  },
  {
    id: "security",
    name: "Security",
    description: "Cameras first, then every way in and what just happened",
    slots: [
      { size: "4x2", at: { column: 0, row: 0 }, fits: ["camera"] },
      { size: "4x2", at: { column: 4, row: 0 }, fits: ["camera"] },
      { size: "2x2", at: { column: 6, row: 2 }, fits: ["activity"] },
      card("frontLock", "lock"), card("garage", "gate", "lock"), card("alarm", "lock", "gate"),
      ...(["door", "door", "window", "motion"] as const).map(fit => ({ size: "1x1" as const, fits: [fit, "door", "window", "motion", "garage", "lock"] as Fit[] })),
      card("doorbell", "lock", "gate"),
    ],
  },
];

/** What a template can link to: devices worth showing, Hearth's scenes, and its own cameras. */
function candidatesOf({ devices, cameras, scenes }: TemplateHome): Candidate[] {
  return [
    ...devices.filter(shownByDefault).map(device => ({ link: device.id, kind: device.kind, device })),
    ...scenes.map(scene => ({ link: sceneTileId(scene.id), kind: "scene" as const })),
    ...cameras.map(camera => ({ link: cameraTileId(camera.id), kind: "camera" as const })),
  ];
}

/**
 * A template's tiles for this home. Placed slots choose first, so the big light takes the best dimmable one; each
 * slot takes the first unused device matching its first fit that has one, at a size that kind can be.
 */
export function templateTiles(template: DashboardTemplate, home: TemplateHome): TileConfig[] {
  const pool = candidatesOf(home);
  const used = new Set<string>();
  const fill = ({ size, fits, at }: TemplateSlot): TileConfig | null => {
    for (const fit of fits) {
      const found = isWidgetFit(fit) ? { link: null, kind: fit } : pool.find(candidate => !used.has(candidate.link) && FITS[fit](candidate) && suits(candidate, size));
      if (!found) continue;
      if (found.link) used.add(found.link);
      return { id: newTileId(), kind: found.kind, link: found.link, size, ...(at ? { at: { 8: at } } : {}) };
    }
    return null;
  };
  const order = template.slots.map((slot, index) => ({ slot, index })).sort((a, b) => Number(!a.slot.at) - Number(!b.slot.at));
  const tiles = new Map(order.map(({ slot, index }) => [index, fill(slot)]));
  return template.slots.flatMap((_, index) => tiles.get(index) ?? []);
}

const FIT_KIND: Record<Fit, TileKind> = {
  frontLock: "lock", lock: "lock", garage: "cover", gate: "cover", door: "binary_sensor", window: "binary_sensor", motion: "binary_sensor", doorbell: "event",
  thermostat: "thermostat", light: "light", dimmable: "light", fan: "fan", switch: "switch", camera: "camera", media: "media_player", alarm: "alarm", scene: "scene",
};

/** The template as designed, every slot filled with its first fit and linked to nothing, to show before a home is connected. */
export const idealTiles = (template: DashboardTemplate): TileConfig[] => template.slots.map(({ size, fits: [fit], at }) =>
  ({ id: newTileId(), kind: isWidgetFit(fit) ? fit : FIT_KIND[fit], link: null, size, ...(at ? { at: { 8: at } } : {}) }));

/** Whether a template has anything of this home's to show, beyond its widgets. */
export const fitsHome = (tiles: TileConfig[]) => tiles.some(tile => tile.link !== null);
