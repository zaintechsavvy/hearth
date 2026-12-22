import { SIZE_OPTIONS, spanOf, type SizeOption, type TileConfig, type TileKind, type TileSize } from "./layout";
import { arrange, byPosition, type Span } from "./placement";

/** What a narrow tile grows into on a phone, first allowed for its kind wins; the rest keep their size. */
const WIDER: Partial<Record<TileSize, TileSize[]>> = {
  "1x1": ["2x1", "2x2"],
  "1x2": ["2x2"],
  "2x3": ["4x3"],
  "3x3": ["4x3", "4x2"],
};

/** What a kind shows instead on a phone: a sensor's chart gets the wide one, and Activity and energy keep one column. */
const INSTEAD: Partial<Record<TileKind, Partial<Record<TileSize, TileSize>>>> = {
  sensor: { "2x2": "4x2" },
  activity: { "4x2": "2x2" },
  energy: { "4x2": "2x2" },
};

/** Tiles that are mostly rows of text, which a phone gives the whole width at the height they were given. */
const LISTS = new Set<TileKind>([
  "activity", "calendar", "reminders", "todo", "timers", "medications", "plants", "packages", "departures", "bins", "appliances", "notes",
  "people", "announce", "energy", "wifi", "health",
]);

/** Sizes of other kinds that truncate at half a phone's width. */
const CRAMPED: Partial<Record<TileKind, TileSize[]>> = {
  light: ["2x1"],
  leak: ["2x1"],
  clock: ["2x2"],
  countdown: ["2x2"],
  vacuum: ["2x2"],
  media_player: ["2x2"],
};

/**
 * The cells a tile covers on a phone, which can differ from the template it draws. A phone's rows are taller than a
 * tablet's, so a wide large thermostat takes two: the dial fills the height with the name and modes beside it.
 */
export function phoneSpan({ kind, size, options }: Pick<TileConfig, "kind" | "size" | "options">): Span {
  const span = spanOf(size);
  if (kind === "media_player" && size === "4x2") return { columns: 4, rows: options?.variant === "upnext" ? 4 : 3 };
  if (kind === "thermostat" && size === "4x3") return { columns: 4, rows: 2 };
  return LISTS.has(kind) || CRAMPED[kind]?.includes(size) ? { columns: 4, rows: span.rows } : span;
}

export function phoneSize({ kind, size, phone }: Pick<TileConfig, "kind" | "size" | "phone">): TileSize {
  const allowed = SIZE_OPTIONS[kind].map(option => option.size);
  if (phone && allowed.includes(phone.size)) return phone.size;
  if (kind === "camera") return "4x2";
  if (kind === "thermostat") return spanOf(size).rows >= 3 ? "4x3" : "4x2";
  const instead = INSTEAD[kind]?.[size];
  if (instead) return instead;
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
  return [...tiles].sort((a, b) => order(a.id, b.id)).map(tile => ({ ...phoneTile(tile), at: undefined }));
}

/** A tile as a phone draws it: at its phone size, with the phone's variant. */
export const phoneTile = (tile: TileConfig): TileConfig => ({ ...tile, size: phoneSize(tile), options: phoneOptions(tile) });

/** The template a phone draws now, as one the tile can keep, so a change to its shared size leaves the phone alone. */
export function frozenPhone(tile: Pick<TileConfig, "kind" | "size" | "options" | "phone">): TileConfig["phone"] {
  if (tile.phone) return tile.phone;
  const size = phoneSize(tile);
  return SIZE_OPTIONS[tile.kind].some(option => option.size === size) ? { size, variant: tile.options?.variant } : undefined;
}

/** On a phone a pick is the tile's phone template; elsewhere it is the shared size, and a phone with no template keeps the one it draws now. */
export function resizeTile(tile: TileConfig, option: SizeOption, onPhone: boolean): Partial<TileConfig> {
  if (onPhone) return { phone: { size: option.size, variant: option.variant } };
  const variant = SIZE_OPTIONS[tile.kind].some(other => other.variant) ? { options: { ...tile.options, variant: option.variant } } : {};
  return { phone: frozenPhone(tile), size: option.size, ...variant };
}

function phoneOptions({ kind, options, phone }: Pick<TileConfig, "kind" | "options" | "phone">): TileConfig["options"] {
  return phone && SIZE_OPTIONS[kind].some(option => option.size === phone.size) ? { ...options, variant: phone.variant } : options;
}
