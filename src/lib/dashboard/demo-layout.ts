import { createTile, newTileId, suggestedTiles, type SavedTile, type TileConfig, type TileSource } from "./layout";

/** Kinds the demo's own widgets already cover, Energy and Who's home, so each does not take a tile too. */
const DEMO_LEFT_OUT = new Set(["sensor", "todo", "person"]);
/** Kinds that sit best as a single square in the demo: a door you tap to lock or open. */
const DEMO_SQUARE = new Set(["lock", "cover"]);
export const DEMO_PLACE = { name: "Toronto", region: "Ontario, Canada", latitude: 43.6532, longitude: -79.3832 };

/**
 * The tiles a demo home arrives with, after whatever `layout` already holds, so there is something to try straight
 * away. On an empty dashboard it also brings the widgets worth seeing.
 */
export function demoTiles(sources: TileSource[], integrationId: string, layout: SavedTile[]): TileConfig[] {
  const placed = new Set(layout.map(tile => tile.kind === undefined ? tile.id : tile.link));
  const own = sources.filter(source => source.id.startsWith(`${integrationId}:`) && !placed.has(source.id) && !DEMO_LEFT_OUT.has(source.kind));
  const suggested = suggestedTiles(own.filter(source => source.kind !== "camera")).map(tile => DEMO_SQUARE.has(tile.kind) ? { ...tile, size: "1x1" as const } : tile);
  if (!suggested.length) return [];
  const take = (native: string, size: TileConfig["size"]) => {
    const index = suggested.findIndex(tile => tile.link === `${integrationId}:${native}`);
    return index < 0 ? [] : [{ ...suggested.splice(index, 1)[0], size }];
  };
  const porchCamera = own.find(source => source.kind === "camera");
  // Laid out like the Home template on an 8 column grid: the front door, a wide thermostat and the garage, then the
  // porch camera, today's weather and the music, with the household widgets after.
  const lead = layout.length === 0 ? [
    ...take("front-lock", "2x2"),
    ...take("thermostat", "4x2"),
    ...take("garage", "2x2"),
    ...(porchCamera ? [{ id: newTileId(), kind: "camera" as const, link: porchCamera.id, size: "4x2" as const, options: { video: "snapshots" as const, every: 30 } }] : []),
    createTile("weather", null, false, { size: "2x2", options: { place: DEMO_PLACE } }),
    ...take("music", "2x2"),
    ...take("kitchen-pendants", "2x2"),
    createTile("people"),
    ...take("alarm", "2x1"),
    createTile("activity", null, false, { size: "2x3" }),
  ] : [];
  return [...lead, ...suggested];
}
