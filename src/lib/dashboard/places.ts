import type { Device } from "@/lib/devices/types";
import { resolveLayout, type DashboardPage, type ScreenKind, type TileConfig, type TileSource } from "./layout";

export type PlaceKind = "page" | "room";

/** Somewhere the dashboard can show: a saved page, laid out by hand, or a room, which gathers its devices' tiles from every page. */
export interface Place {
  kind: PlaceKind;
  /** A page's id, or a room's name. */
  id: string;
  name: string;
}

export interface PlaceHome {
  pages: DashboardPage[];
  rooms: string[];
  devices: Pick<Device, "id" | "room">[];
}

export const placeKey = ({ kind, id }: Pick<Place, "kind" | "id">) => `${kind}:${id}`;
export const pagePlace = (page: Pick<DashboardPage, "id" | "name">): Place => ({ kind: "page", id: page.id, name: page.name });
export const roomPlace = (room: string): Place => ({ kind: "room", id: room, name: room });

function roomsByDevice(home: PlaceHome) {
  const rooms = new Map<string, string>();
  for (const device of home.devices) if (device.room && !rooms.has(device.id)) rooms.set(device.id, device.room);
  return rooms;
}

const tilesOn = (page: DashboardPage, sources: TileSource[], screen: ScreenKind) =>
  resolveLayout(page.layout, sources).filter(tile => !tile.when?.screen || tile.when.screen === screen);

/**
 * Every page, then the rooms in the home's order: those with a tile on this kind of screen, those with no devices yet,
 * which someone made to fill, and the one open. A room whose devices have no tiles has nothing to show, so it stays out.
 */
export function placesOf(home: PlaceHome, sources: TileSource[], screen: ScreenKind, open: string | null): Place[] {
  const rooms = roomsByDevice(home);
  const tiled = new Set(home.pages.flatMap(page => tilesOn(page, sources, screen).flatMap(tile => rooms.get(tile.link ?? "") ?? [])));
  const furnished = new Set(rooms.values());
  return [
    ...home.pages.map(pagePlace),
    ...home.rooms.filter(room => tiled.has(room) || !furnished.has(room) || room === open).map(roomPlace),
  ];
}

/** A room's tiles from every page in order, each device once, with the page each came from. */
export function roomTiles(room: string, home: PlaceHome, sources: TileSource[], screen: ScreenKind): { tile: TileConfig; page: string }[] {
  const rooms = roomsByDevice(home);
  const devices = new Set<string>(), ids = new Set<string>();
  return home.pages.flatMap(page => tilesOn(page, sources, screen).flatMap(tile => {
    if (!tile.link || rooms.get(tile.link) !== room || devices.has(tile.link) || ids.has(tile.id)) return [];
    devices.add(tile.link);
    ids.add(tile.id);
    return [{ tile, page: page.id }];
  }));
}

/** The page holding most of a room's tiles, the first on a tie, which editing the room opens; null when none does. */
export function roomSource(room: string, home: PlaceHome, sources: TileSource[], screen: ScreenKind): string | null {
  const counts = new Map<string, number>();
  for (const { page } of roomTiles(room, home, sources, screen)) counts.set(page, (counts.get(page) ?? 0) + 1);
  let best: string | null = null;
  for (const page of home.pages) if ((counts.get(page.id) ?? 0) > (best === null ? 0 : counts.get(best) ?? 0)) best = page.id;
  return best;
}

/** The rooms' saved order after moving one past the next room shown, which may skip rooms with no tiles here. */
export function movedRoomOrder(rooms: string[], shown: string[], room: string, by: 1 | -1): string[] | null {
  const neighbour = shown[shown.indexOf(room) + by];
  if (!shown.includes(room) || neighbour === undefined) return null;
  const order = rooms.filter(item => item !== room);
  const at = order.indexOf(neighbour);
  if (at < 0) return null;
  order.splice(by > 0 ? at + 1 : at, 0, room);
  return order;
}
