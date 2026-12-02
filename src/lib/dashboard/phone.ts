import { SIZE_OPTIONS, spanOf, type TileConfig, type TileSize } from "./layout";
import { arrange, byPosition } from "./placement";

/** What a narrow tile grows into on a phone, first allowed for its kind wins; the rest keep their size. */
const WIDER: Partial<Record<TileSize, TileSize[]>> = {
  "1x1": ["2x1", "2x2"],
  "1x2": ["2x2"],
  "2x3": ["4x3"],
  "3x3": ["4x3", "4x2"],
};

export function phoneSize({ kind, size }: Pick<TileConfig, "kind" | "size">): TileSize {
  if (kind === "camera") return "4x2";
  if (kind === "thermostat") return "4x3";
  const allowed = SIZE_OPTIONS[kind].map(option => option.size);
  return WIDER[size]?.find(wider => allowed.includes(wider)) ?? size;
}

/**
 * A phone's arrangement, worked out at render time and never saved: the tiles in the order they read on the
 * four-column grid, each at its phone size, packed from the top.
 */
export function phoneTiles(tiles: TileConfig[]): TileConfig[] {
  const byId = new Map(tiles.map(tile => [tile.id, tile]));
  const cells = arrange(tiles.map(tile => tile.id), id => spanOf(byId.get(id)!.size), 4, id => byId.get(id)?.at?.[4]);
  const order = byPosition(cells);
  return [...tiles].sort((a, b) => order(a.id, b.id)).map(tile => ({ ...tile, size: phoneSize(tile), at: undefined }));
}
