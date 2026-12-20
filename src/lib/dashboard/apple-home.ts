import type { ActivityEntry } from "@/lib/activity-types";
import type { Device } from "@/lib/devices/types";
import type { SavedTile, TileConfig, TileIcon, TileKind } from "./layout";

/** The hardware behind one of a connection's devices, by Hearth's device id. */
export interface Hardware {
  id: string;
  /** The connection's own id for the physical device, shared by every device it has. */
  device: string;
  serial: string | null;
  manufacturer: string | null;
  model: string | null;
  /** The physical device's own name, before anyone renamed it in the connection. */
  name?: string | null;
}

const ON_OFF: ReadonlySet<string> = new Set(["light", "switch", "fan"]);
const likeKind = (a: string, b: string) => a === b || (ON_OFF.has(a) && ON_OFF.has(b));
const sameText = (a: string | null | undefined, b: string | null | undefined) => (a ?? "").trim().localeCompare((b ?? "").trim(), undefined, { sensitivity: "accent" }) === 0;
/** Letters and digits alone, as HomeKit names keep them: HomeKit Bridge drops other characters from the names it gives. */
const bare = (text: string | null | undefined) => (text ?? "").normalize("NFKD").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");

/**
 * The fields the Hearth app writes into a link to an Apple Home device,
 * `homekit:<accessory>:<service>?name=…&service=…&type=…&room=…&own=…&home=…&maker=…&model=…`, or null for any other
 * link, such as an Apple Home camera's. `own` is the name the accessory gives itself, whatever Apple Home calls it.
 * Older links may carry `serial`, which HomeKit stopped giving apps in iOS 11.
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
 * the tile, else the entity Home Assistant's HomeKit Bridge made the accessory from, else the one with the accessory's
 * serial number, else the one of a like kind named as the accessory names itself, else the only one of a like kind
 * with its Apple Home name in its room.
 */
export function homeKitTwin(tile: Pick<TileConfig, "link" | "kind" | "options">, devices: readonly Device[], hardware: readonly Hardware[] = []): Device | undefined {
  const picked = tile.options?.twin;
  if (picked !== undefined) return devices.find(device => device.id === picked);
  const fields = appleHomeFields(tile.link);
  if (!fields) return undefined;
  const alike = devices.filter(device => !device.auxiliary && likeKind(device.kind, tile.kind));
  return bridged(fields, devices) ?? bySerial(fields, tile.kind, alike, hardware) ?? byOwnName(fields, tile.kind, alike, hardware) ?? byName(fields, alike);
}

/**
 * HomeKit Bridge gives each accessory the id of the entity it bridges as its serial number (`fan.bedroom`), whatever
 * either is called and however Apple Home shows it, so that entity is the twin outright.
 */
function bridged(fields: Map<string, string>, devices: readonly Device[]) {
  const serial = fields.get("serial")?.trim().toLowerCase();
  if (!serial || !/^[a-z_]+\.\w+$/.test(serial)) return undefined;
  const found = devices.filter(device => device.id === `${device.integrationId}:${serial}`);
  return found.length === 1 ? found[0] : undefined;
}

function bySerial(fields: Map<string, string>, kind: TileKind, alike: Device[], hardware: readonly Hardware[]) {
  const serial = fields.get("serial");
  if (!serial) return undefined;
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

/**
 * The device named as the accessory names itself, which HomeKit gives apps however the accessory is renamed in Apple
 * Home: HomeKit Bridge names an accessory after its entity, and HomeKit Controller names the device it adds to Home
 * Assistant's registry after the accessory. A device of the tile's own kind wins over another kind of the same
 * accessory, such as a ceiling fan's light.
 */
function byOwnName(fields: Map<string, string>, kind: TileKind, alike: Device[], hardware: readonly Hardware[]) {
  const own = bare(fields.get("own"));
  if (!own) return undefined;
  const registered = new Map(hardware.map(item => [item.id, item.name]));
  const all = alike.filter(device => [device.sourceName, device.name, registered.get(device.id)].some(name => name && bare(name) === own));
  const same = all.filter(device => device.kind === kind);
  const twins = same.length ? same : all;
  return twins.length === 1 ? twins[0] : undefined;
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

/**
 * What Activity shows of Apple Home tiles, by the key the Hearth app's reports are filed under and by the tile's twin:
 * the tile's name (its label, else its Apple Home name), room and icon, the twin each key's lines belong to, and the keys
 * and twins of tiles kept out of Activity. A labelled tile names a device before one without.
 */
export function appleHomeActivity(pages: readonly { layout: SavedTile[] }[], twins: Readonly<Record<string, string>> = {}) {
  const names = new Map<string, { name: string; room: string | null }>();
  const labelled = new Set<string>();
  const icons = new Map<string, TileIcon>();
  const kinds = new Map<string, TileKind>();
  const twinOf = new Map<string, string>();
  const quiet = new Set<string>();
  for (const tile of appleTiles(pages)) {
    const key = appleHomeKey(tile.link);
    if (!key) continue;
    const fields = appleHomeFields(tile.link)!;
    const twin = twins[tile.id];
    const label = tile.label?.trim();
    const name = label || fields.get("name")!;
    for (const id of twin ? [key, twin] : [key]) {
      if (!names.has(id) || (label && !labelled.has(id))) names.set(id, { name, room: fields.get("room") ?? null });
      if (label) labelled.add(id);
      if (tile.icon && !icons.has(id)) icons.set(id, tile.icon);
      if (tile.options?.quiet) quiet.add(id);
    }
    if (twin && !twinOf.has(key)) twinOf.set(key, twin);
    if (!kinds.has(key)) kinds.set(key, tile.kind);
  }
  return { names, icons, kinds, twinOf, quiet };
}

/** A line about an Apple Home device under its tile's name and room, and under its twin's id when it has one, so the app's reports and the twin's own lines are one device's. */
export function asTiled(entry: ActivityEntry, apple: Pick<ReturnType<typeof appleHomeActivity>, "names" | "twinOf">): ActivityEntry {
  if (!entry.deviceId || entry.deviceIds) return entry;
  const deviceId = apple.twinOf.get(entry.deviceId) ?? entry.deviceId;
  const named = apple.names.get(deviceId);
  if (!named && deviceId === entry.deviceId) return entry;
  return { ...entry, deviceId, ...(named ? { name: named.name, room: named.room ?? entry.room } : {}) };
}

/** A line the Hearth app reported and one from a connection this close together, telling the same change, may be one change. */
const ECHO_MS = 5000;

/**
 * Lines without the connection's line for a change the Hearth app also reported, for an Apple Home device whose twin
 * was not found: the app's line, under the tile's name, takes who and how from it when it does not say who. They are taken for one change only
 * when nothing else could be meant: one line each side within seconds, of the same change, and the connection's device
 * of a like kind, on no tile of its own and the twin of no other tile.
 */
export function withoutEchoes(entries: ActivityEntry[], pages: readonly { layout: SavedTile[] }[], devices: ReadonlyMap<string, Device>, twins: Readonly<Record<string, string>>): ActivityEntry[] {
  const { kinds } = appleHomeActivity(pages);
  const tiled = new Set([...Object.values(twins), ...pages.flatMap(page => page.layout.flatMap(tile => tile.kind !== undefined && tile.link ? [tile.link] : []))]);
  const near = (a: ActivityEntry, b: ActivityEntry) => a.what === b.what && Math.abs(Date.parse(a.at) - Date.parse(b.at)) <= ECHO_MS;
  const reported = entries.filter(entry => entry.deviceId && kinds.has(entry.deviceId) && !entry.deviceIds);
  const theirs = entries.filter(entry => {
    const device = entry.deviceId ? devices.get(entry.deviceId) : undefined;
    return device && !entry.deviceIds && !tiled.has(device.id);
  });
  // One change can reach Hearth twice from the connection, as the monitor saw it and as its logbook has it.
  const echoes = new Map<ActivityEntry, ActivityEntry[]>();
  const dropped = new Set<ActivityEntry>();
  for (const line of reported) {
    const kind = kinds.get(line.deviceId!)!;
    const matches = theirs.filter(other => near(line, other) && likeKind(devices.get(other.deviceId!)!.kind, kind));
    const rivals = reported.filter(other => other !== line && matches.some(match => near(other, match)));
    if (new Set(matches.map(match => match.deviceId)).size !== 1 || rivals.length || matches.some(match => dropped.has(match))) continue;
    echoes.set(line, matches);
    for (const match of matches) dropped.add(match);
  }
  if (!echoes.size) return entries;
  return entries.filter(entry => !dropped.has(entry)).map(entry => {
    const echo = echoes.get(entry);
    const told = echo && !entry.by ? echo.find(match => match.by) ?? echo.find(match => match.via) : undefined;
    return told ? { ...entry, by: told.by, via: told.via } : entry;
  });
}
