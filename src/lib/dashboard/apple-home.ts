import type { Device } from "@/lib/devices/types";
import type { SavedTile, TileConfig, TileKind } from "./layout";

/** The hardware behind one of a connection's devices, by Hearth's device id. */
export interface Hardware {
  id: string;
  /** The connection's own id for the physical device, shared by every device it has. */
  device: string;
  serial: string | null;
  manufacturer: string | null;
  model: string | null;
}

const ON_OFF: ReadonlySet<string> = new Set(["light", "switch", "fan"]);
const likeKind = (a: string, b: string) => a === b || (ON_OFF.has(a) && ON_OFF.has(b));
const sameText = (a: string | null | undefined, b: string | null | undefined) => (a ?? "").trim().localeCompare((b ?? "").trim(), undefined, { sensitivity: "accent" }) === 0;

/**
 * The fields the Hearth app writes into a link to an Apple Home device,
 * `homekit:<accessory>:<service>?name=…&service=…&type=…&room=…&home=…&serial=…&maker=…&model=…`, or null for any
 * other link, such as an Apple Home camera's.
 */
export function appleHomeFields(link: string | null | undefined): Map<string, string> | null {
  if (!link || !/^homekit:[^:?]+:[^:?]+\?/.test(link)) return null;
  return new Map(link.slice(link.indexOf("?") + 1).split("&").flatMap(pair => {
    const [key, value = ""] = pair.split("=");
    try {
      const text = decodeURIComponent(value);
      return text ? [[key, text] as const] : [];
    } catch {
      return [];
    }
  }));
}

/** One Apple Home device however each phone links it: HomeKit gives every phone its own ids for it, but the same names. */
export function appleHomeKey(link: string | null | undefined): string | null {
  const fields = appleHomeFields(link);
  if (!fields?.get("name")) return null;
  return `homekit:${["name", "service", "type", "room"].map(key => fields.get(key)?.toLocaleLowerCase() ?? "").join("|")}`;
}

/**
 * The device a connection such as Home Assistant has for the accessory an Apple Home tile links to: the one picked on
 * the tile, else the one with the accessory's serial number, else the only one of a like kind with its name in its room.
 */
export function homeKitTwin(tile: Pick<TileConfig, "link" | "kind" | "options">, devices: readonly Device[], hardware: readonly Hardware[] = []): Device | undefined {
  const picked = tile.options?.twin;
  if (picked !== undefined) return devices.find(device => device.id === picked);
  const fields = appleHomeFields(tile.link);
  if (!fields) return undefined;
  const alike = devices.filter(device => !device.auxiliary && likeKind(device.kind, tile.kind));
  return bySerial(fields, tile.kind, alike, hardware) ?? byName(fields, alike);
}

function bySerial(fields: Map<string, string>, kind: TileKind, alike: Device[], hardware: readonly Hardware[]) {
  const serial = fields.get("serial");
  if (!serial) return undefined;
  // Home Assistant's HomeKit Bridge gives each accessory it bridges the entity's id as its serial number.
  const bridged = alike.filter(device => device.id === `${device.integrationId}:${serial}`);
  if (bridged.length === 1) return bridged[0];
  const byId = new Map(alike.map(device => [device.id, device]));
  let found = hardware.filter(item => sameText(item.serial, serial) && byId.has(item.id));
  const maker = fields.get("maker"), model = fields.get("model");
  const made = found.filter(item => (!maker || !item.manufacturer || sameText(item.manufacturer, maker)) && (!model || !item.model || sameText(item.model, model)));
  if (made.length) found = made;
  const all = found.map(item => byId.get(item.id)!), same = all.filter(device => device.kind === kind);
  // A ceiling fan with a light is one accessory: its fan tile is the fan, its light tile the light.
  const twins = same.length ? same : all;
  return twins.length === 1 ? twins[0] : twins.length > 1 ? byName(fields, twins, false) : undefined;
}

/** The only device with the accessory's (or service's) name, in its room when `placed`, by the connection's names or Hearth's. */
function byName(fields: Map<string, string>, devices: Device[], placed = true) {
  const name = fields.get("service") || fields.get("name");
  if (!name) return undefined;
  const room = fields.get("room") ?? null;
  const twins = devices.filter(device => [device.name, device.sourceName].some(own => own !== undefined && sameText(own, name))
    && (!placed || [device.room, device.sourceRoom].some(own => own !== undefined && sameText(own, room))));
  return twins.length === 1 ? twins[0] : undefined;
}

const appleTiles = (pages: readonly { layout: SavedTile[] }[]) =>
  pages.flatMap(page => page.layout).filter((tile): tile is TileConfig => tile.kind !== undefined && tile.kind !== "camera" && appleHomeFields(tile.link) !== null);

/** Each Apple Home tile's twin, by tile id. */
export function tileTwins(pages: readonly { layout: SavedTile[] }[], devices: readonly Device[], hardware: readonly Hardware[]): Record<string, string> {
  return Object.fromEntries(appleTiles(pages).flatMap(tile => {
    const twin = homeKitTwin(tile, devices, hardware);
    return twin ? [[tile.id, twin.id]] : [];
  }));
}

/** The first Apple Home tile for the device a link stands for, made on this phone or another. */
export function appleHomeTile(pages: readonly { layout: SavedTile[] }[], link: string): TileConfig | undefined {
  const key = appleHomeKey(link);
  return key ? appleTiles(pages).find(tile => appleHomeKey(tile.link) === key) : undefined;
}

/** What the Hearth app reported of Apple Home devices reads under their tiles' names, and not at all from a tile kept out of Activity. */
export function appleHomeActivity(pages: readonly { layout: SavedTile[] }[]) {
  const names = new Map<string, { name: string; room: string | null }>();
  const quiet = new Set<string>();
  for (const tile of appleTiles(pages)) {
    const key = appleHomeKey(tile.link);
    if (!key) continue;
    const name = tile.label?.trim();
    if (name && !names.has(key)) names.set(key, { name, room: appleHomeFields(tile.link)?.get("room") ?? null });
    if (tile.options?.quiet) quiet.add(key);
  }
  return { names, quiet };
}
