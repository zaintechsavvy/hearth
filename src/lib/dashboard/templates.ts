import type { Cell } from "./placement";
import { isWidget, newTileId, slotLink, type TileConfig, type TileKind, type TileSize } from "./layout";

export interface TemplateSlot {
  size: TileSize;
  /** What the tile is: a widget as itself, anything else a slot tile waiting for a device of this kind. */
  kind: TileKind;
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

const small = (kind: TileKind): TemplateSlot => ({ size: "1x1", kind });
const card = (kind: TileKind): TemplateSlot => ({ size: "2x1", kind });

export const TEMPLATES: DashboardTemplate[] = [
  {
    id: "home",
    name: "Home",
    description: "Front door, climate, and garage up top, lights in the middle, cameras below",
    slots: [
      { size: "2x2", at: { column: 0, row: 0 }, kind: "lock" },
      { size: "4x2", at: { column: 2, row: 0 }, kind: "thermostat" },
      { size: "2x2", at: { column: 6, row: 0 }, kind: "cover" },
      { size: "2x2", at: { column: 1, row: 2 }, kind: "light" },
      { size: "2x2", at: { column: 6, row: 2 }, kind: "activity" },
      small("light"), small("light"), small("fan"), small("binary_sensor"),
      small("light"), small("light"), small("fan"), small("binary_sensor"),
      { size: "4x2", kind: "camera" },
      { size: "4x2", kind: "camera" },
    ],
  },
  {
    id: "media",
    name: "Media room",
    description: "The music player front and centre, with climate, lights, and scenes",
    slots: [
      { size: "4x2", at: { column: 0, row: 0 }, kind: "media_player" },
      { size: "2x2", at: { column: 4, row: 0 }, kind: "thermostat" },
      { size: "2x2", at: { column: 0, row: 2 }, kind: "light" },
      small("light"), small("light"), small("light"), small("fan"),
      { size: "2x2", kind: "media_player" },
      card("scene"), card("scene"), card("light"), card("switch"),
    ],
  },
  {
    id: "minimal",
    name: "Minimal",
    description: "A wide thermostat, the locks, and a few lights",
    slots: [
      { size: "4x2", at: { column: 0, row: 0 }, kind: "thermostat" },
      card("lock"), card("lock"),
      card("light"), card("light"), card("light"), card("light"), card("light"), card("switch"),
    ],
  },
  {
    id: "security",
    name: "Security",
    description: "Cameras first, then every way in and what just happened",
    slots: [
      { size: "4x2", at: { column: 0, row: 0 }, kind: "camera" },
      { size: "4x2", at: { column: 4, row: 0 }, kind: "camera" },
      { size: "2x2", at: { column: 6, row: 2 }, kind: "activity" },
      card("lock"), card("cover"), card("alarm"),
      small("binary_sensor"), small("binary_sensor"), small("binary_sensor"), small("binary_sensor"),
      card("event"),
    ],
  },
];

/** A template's tiles: its widgets as they are, and a slot tile (`slot:<kind>`) for each device it wants, for the person to pick. */
export const templateTiles = (template: DashboardTemplate): TileConfig[] => template.slots.map(({ size, kind, at }) =>
  ({ id: newTileId(), kind, link: isWidget(kind) ? null : slotLink(kind), size, ...(at ? { at: { 8: at } } : {}) }));
