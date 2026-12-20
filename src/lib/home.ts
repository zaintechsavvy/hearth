import "server-only";
import { and, eq } from "drizzle-orm";
import { db } from "@/lib/db";
import { activity, camera, deviceOverride, integration, preference, scene, spotifyLink, widgetItem } from "@/lib/db/schema";
import { commandChange } from "@/lib/activity-diff";
import { unseal } from "@/lib/crypto";
import { homeKitSnapshotTimes } from "@/lib/homekit-snapshots";
import type { WidgetItem } from "@/lib/widgets/items";
import { HOME_PAGE_ID, tileNames, withoutOrphanTiles, type DashboardPage, type SavedTile } from "@/lib/dashboard/layout";
import { tileTwins, type Hardware } from "@/lib/dashboard/apple-home";
import type { HearthScene } from "@/lib/scenes/types";
import { deviceId, parseDeviceId, type Device, type DeviceCommand, showAs, type SwitchableKind } from "@/lib/devices/types";
import { createProvider } from "@/lib/integrations/registry";
import { withFanTimers } from "@/lib/devices/fan-timers";
import { fanTimersFor, forgetFanTimers, noteFanTimer } from "@/lib/fan-timers";
import { activityTopic, integrationTopic, publish } from "@/lib/live/bus";
import { IntegrationError, type IntegrationKind, type Provider } from "@/lib/integrations/types";
import { noteCommand } from "@/lib/monitor/attribution";
import { DEFAULT_ALERTS } from "@/lib/activity-types";
import { DEFAULT_SECURITY, type OpenMethod } from "@/lib/security-types";
import { isServerless } from "@/lib/setup-check";
import { sunTimes } from "@/lib/automations/sun";
import { DEFAULT_BEDTIME, type BedtimeSettings } from "@/lib/bedtime";

export interface IntegrationStatus {
  id: string;
  name: string;
  kind: IntegrationKind;
  ok: boolean;
  error: string | null;
  deviceCount: number;
  /** Things the integration has that Hearth cannot show yet, counted by type. */
  unsupported: Record<string, number>;
}

export interface HomeCamera {
  id: string;
  name: string;
  sourceName?: string;
}

export interface HomeSnapshot {
  devices: Device[];
  integrations: IntegrationStatus[];
  cameras: HomeCamera[];
  scenes: HearthScene[];
  /** The first page's tiles; the same as `pages[0].layout`. */
  layout: SavedTile[];
  pages: DashboardPage[];
  /** Every room in display order: the person's own first, as they arranged them, then the rest alphabetically. */
  rooms: string[];
  /** Bins, medications, countdowns, notes, Wi-Fi, timers, and plants, so every screen updates live. */
  widgets: WidgetItem[];
  /** How opening the home is confirmed here; the PIN itself never leaves the server. */
  openMethod: OpenMethod;
  /** The household PIN's length, when it is known, so the keypad confirms on the last digit. Never the PIN itself. */
  pinLength: number | null;
  /** Today's sunrise and sunset at the home's location, when it is set. */
  sun: { sunrise: string; sunset: string } | null;
  /** What the good night check does here. */
  bedtime: BedtimeSettings;
  /** A Transitland key is saved, so departures tiles can load. */
  transitReady: boolean;
  /** Departures show made-up sample times, until a real key is added. */
  transitSample: boolean;
  /** An Immich album is set for the wall tablet's photo frame. */
  photoAlbum: boolean;
  /** Spotify is signed in from Hearth itself, so the music library uses it. */
  spotifyLinked: boolean;
  /** When the Hearth app last sent a picture of each Apple Home camera, by the id in its tile's `homekit:` link. */
  homekitSnapshots: Record<string, string>;
  /** The device a connection has for each Apple Home tile's accessory, by tile id. */
  twins: Record<string, string>;
  /** Apple Home devices muted in Activity that no tile keeps out, by the `homekit:` key their changes are written under. */
  appleQuiet: string[];
}

type Override = { name: string | null; room: string | null; kind?: SwitchableKind | null; camera?: string | null; quiet?: boolean; hideListen?: boolean; hideTalk?: boolean; asDoorbell?: boolean };

/** When each sensor shown as a doorbell last turned on, so turning off again is not a second ring. */
const doorbellOn = new Map<string, string>();

/** A sensor or button turned into a doorbell: its last turn on, or its last press, is the ring. */
function asDoorbell(device: Device): Device {
  if (device.kind === "event") return device.eventClass === "doorbell" ? device : { ...device, eventClass: "doorbell", doorbellFrom: "event" };
  if (device.kind !== "binary_sensor") return device;
  if (device.active && device.changedAt) doorbellOn.set(device.id, device.changedAt);
  const { id, integrationId, name, nameGuessed, room, available, auxiliary, changedAt, quiet } = device;
  return { id, integrationId, name, nameGuessed, room, available, auxiliary, changedAt, quiet, kind: "event", eventClass: "doorbell", last: doorbellOn.get(id) ?? changedAt ?? null, doorbellFrom: "binary_sensor" };
}

/** A device named on its tile goes by that name everywhere, as in Activity, scenes and alerts, until it is renamed, which clears the tile's. */
export function withTileNames(devices: Device[], names: ReadonlyMap<string, string>): Device[] {
  return devices.map(device => {
    const name = names.get(device.id);
    if (!name || name === device.name) return device;
    const named = { ...device, name, sourceName: device.sourceName ?? device.name };
    delete named.nameGuessed;
    return named;
  });
}

/** Hearth's names and rooms over the integration's, keeping the originals so they can be shown and restored. */
export function applyOverride<T extends Device>(device: T, override: Override | undefined): T {
  if (!override) return device;
  const next = { ...(override.asDoorbell ? asDoorbell(device) : device) } as T;
  if (override.name) {
    next.sourceName = device.name;
    next.name = override.name;
    delete next.nameGuessed;
  }
  if (override.room !== null) {
    next.sourceRoom = device.room;
    next.room = override.room || null;
  }
  if (next.kind === "event") {
    if (override.camera) next.camera = override.camera;
    if (override.hideListen) next.hideListen = true;
    if (override.hideTalk) next.hideTalk = true;
  }
  if (override.quiet) next.quiet = true;
  if (override.kind && override.kind !== device.kind && (next.kind === "light" || next.kind === "switch" || next.kind === "fan")) return showAs(next, override.kind) as T;
  return next;
}

function openWifi(data: Record<string, unknown>) {
  try {
    return { ...data, password: typeof data.password === "string" && data.password ? unseal<string>(data.password) : "" };
  } catch {
    return { ...data, password: "" };
  }
}

export function orderedRooms(custom: string[], devices: { room: string | null }[]) {
  const own = new Set(custom);
  const others = [...new Set(devices.map(device => device.room).filter((room): room is string => Boolean(room) && !own.has(room as string)))].sort((a, b) => a.localeCompare(b));
  return [...custom, ...others];
}

/** A hosted Hearth reaches home over the internet and may be opening its connection cold, so it waits longer. */
const LIST_TIMEOUT_MS = isServerless() ? 20_000 : 10_000;

function withTimeout<T>(promise: Promise<T>, ms: number, message: string) {
  return Promise.race([promise, new Promise<never>((_, reject) => setTimeout(() => reject(new IntegrationError(message)), ms))]);
}

export function readableError(error: unknown) {
  if (error instanceof IntegrationError) return error.message;
  // Saved tokens are sealed with BETTER_AUTH_SECRET; after it changes they cannot be opened.
  if (error instanceof Error && /unable to authenticate data/i.test(error.message)) return "Hearth cannot read this connection's saved token, likely because BETTER_AUTH_SECRET changed. Remove it and connect again.";
  console.error(error);
  return "Something went wrong. Check the server logs for details.";
}

export async function getPreferences(userId: string) {
  const row = await db.query.preference.findFirst({ where: eq(preference.userId, userId) });
  const layout = row?.layout ?? [];
  const pages: DashboardPage[] = row?.pages.length ? row.pages : [{ id: HOME_PAGE_ID, name: "Home", layout }];
  return { streamRelayUrl: row?.streamRelayUrl ?? null, layout, pages, rooms: row?.rooms ?? [], alerts: { ...DEFAULT_ALERTS, ...row?.alerts }, location: row?.location ?? null, security: row?.security ?? DEFAULT_SECURITY, bedtime: { ...DEFAULT_BEDTIME, ...row?.bedtime }, transit: row?.transit ?? null, photos: row?.photos ?? null, shareBackground: row?.shareBackground ?? false };
}

export async function loadHome(userId: string): Promise<HomeSnapshot> {
  const [rows, preferences, cameraRows, scenes, overrideRows, itemRows, spotify, timers, homekitSnapshots] = await Promise.all([
    db.select().from(integration).where(eq(integration.userId, userId)).orderBy(integration.createdAt),
    getPreferences(userId),
    db.select({ id: camera.id, name: camera.name }).from(camera).where(eq(camera.userId, userId)).orderBy(camera.createdAt),
    db.select({ id: scene.id, name: scene.name, icon: scene.icon, color: scene.color, actions: scene.actions }).from(scene).where(eq(scene.userId, userId)).orderBy(scene.createdAt),
    db.select().from(deviceOverride).where(eq(deviceOverride.userId, userId)),
    db.select().from(widgetItem).where(eq(widgetItem.userId, userId)).orderBy(widgetItem.position, widgetItem.createdAt),
    db.query.spotifyLink.findFirst({ where: eq(spotifyLink.userId, userId), columns: { refreshToken: true } }),
    fanTimersFor(userId),
    homeKitSnapshotTimes(userId),
  ]);
  const overrides = new Map(overrideRows.map(row => [row.deviceId, row]));
  const providers = rows.map(row => createProvider(row));
  const hardware = hardwareFor(rows, providers, preferences.pages);
  const results = await Promise.allSettled(rows.map((row, index) => Promise.resolve().then(() => withTimeout(providers[index].listDevices(), LIST_TIMEOUT_MS, `${row.name} took too long to answer.`))));
  const listed: Device[] = [];
  const integrations = rows.map((row, index): IntegrationStatus => {
    const result = results[index];
    const ok = result.status === "fulfilled";
    if (ok) listed.push(...result.value.devices.map(device => applyOverride(device, overrides.get(device.id))));
    return {
      id: row.id, name: row.name, kind: row.kind, ok,
      error: ok ? null : readableError(result.reason),
      deviceCount: ok ? result.value.devices.length : 0,
      unsupported: ok ? result.value.unsupported : {},
    };
  });
  const timed = withFanTimers(listed, timers);
  if (timed.ended.length) void forgetFanTimers(userId, timed.ended).catch(error => console.error(error));
  const connected = new Set(rows.map(row => row.id));
  const pages = preferences.pages.map(page => ({ ...page, layout: withoutOrphanTiles(page.layout, connected) }));
  const twins = tileTwins(pages, timed.devices, await hardware);
  const devices = withTileNames(timed.devices, tileNames(pages, twins, timed.devices));
  const cameras = cameraRows.map(row => {
    const name = overrides.get(`camera:${row.id}`)?.name;
    return name ? { ...row, name, sourceName: row.name } : row;
  });
  const widgets = itemRows.map(row => ({ id: row.id, kind: row.kind, position: row.position, createdAt: row.createdAt.toISOString(), data: row.kind === "wifi" ? openWifi(row.data) : row.data }) as WidgetItem);
  const times = preferences.location ? sunTimes(new Date(), preferences.location.latitude, preferences.location.longitude) : null;
  const sun = times ? { sunrise: times.sunrise.toISOString(), sunset: times.sunset.toISOString() } : null;
  return { devices, integrations, cameras, scenes, layout: pages[0].layout, pages, rooms: orderedRooms(preferences.rooms, devices), widgets, openMethod: preferences.security.method, pinLength: preferences.security.method === "pin" ? preferences.security.length ?? null : null, sun, bedtime: preferences.bedtime, transitReady: Boolean(preferences.transit), transitSample: Boolean(preferences.transit?.sample), photoAlbum: Boolean(preferences.photos), spotifyLinked: Boolean(spotify?.refreshToken), homekitSnapshots, twins, appleQuiet: overrideRows.filter(row => row.quiet && row.deviceId.startsWith("homekit:")).map(row => row.deviceId) };
}

/** Each connection's hardware, asked for only while an Apple Home tile carries a serial number or its own name to match. */
function hardwareFor(rows: { id: string; name: string }[], providers: Provider[], pages: DashboardPage[]): Promise<Hardware[]> {
  const serials = pages.some(page => page.layout.some(tile => tile.kind !== undefined && tile.link?.startsWith("homekit:") && /[?&](serial|own)=/.test(tile.link)));
  return serials ? listHardware(rows, providers) : Promise.resolve([]);
}

/** A connection that cannot list its hardware is left out. */
async function listHardware(rows: { id: string; name: string }[], providers: Provider[]): Promise<Hardware[]> {
  const lists = await Promise.all(providers.map((provider, index) => provider.hardware
    ? withTimeout(provider.hardware(), LIST_TIMEOUT_MS, `${rows[index].name} took too long to answer.`).catch(error => {
      console.error(`Apple Home twins: ${rows[index].name} did not list its hardware: ${error instanceof Error ? error.message : error}`);
      return [];
    })
    : []));
  return lists.flatMap((list, index) => list.map(({ nativeId, ...item }) => ({ ...item, id: deviceId(rows[index].id, nativeId) })));
}

/** The hardware behind every device of each of the home's connections. */
export async function homeHardware(userId: string) {
  const rows = await db.select().from(integration).where(eq(integration.userId, userId));
  return listHardware(rows, rows.map(row => createProvider(row)));
}

/** Sends a device a command. `by` says who, for the activity log: a person, the assistant, a scene, or an automation. */
export async function runCommand(userId: string, id: string, command: DeviceCommand, by?: string) {
  const parsed = parseDeviceId(id);
  if (!parsed) throw new IntegrationError("Unknown device.");
  const row = await db.query.integration.findFirst({ where: and(eq(integration.id, parsed.integrationId), eq(integration.userId, userId)) });
  if (!row) throw new IntegrationError("Unknown device.");
  if (by) noteCommand(userId, id, by);
  await createProvider(row).execute(parsed.nativeId, command);
  await noteFanTimer(userId, id, command);
  publish(integrationTopic(row.id));
  // A hosted Hearth has no monitor watching for the change, so it writes down who made it; Activity fills in the name.
  const change = by && isServerless() ? commandChange(command) : null;
  if (change) await db.insert(activity).values({ userId, at: new Date(), deviceId: id, name: "", room: null, by, source: "hearth", ...change }).then(() => publish(activityTopic(userId)), () => {});
}

/** Has each integration read its doors and locks again, for a person pulling to refresh; one that cannot is skipped. */
export async function refreshHome(userId: string) {
  const rows = await db.select().from(integration).where(eq(integration.userId, userId));
  await Promise.all(rows.map(row => Promise.resolve().then(() => createProvider(row).refresh?.()).catch(error => console.error(`Refresh: ${row.name} did not reload`, error))));
}

/** The provider behind one of this person's devices, with the id that provider knows it by. */
export async function deviceProvider(userId: string, deviceId: string) {
  const parsed = parseDeviceId(deviceId);
  if (!parsed) return null;
  const row = await db.query.integration.findFirst({ where: and(eq(integration.id, parsed.integrationId), eq(integration.userId, userId)) });
  return row ? { provider: createProvider(row), nativeId: parsed.nativeId } : null;
}

export async function findCamera(userId: string, cameraId: string) {
  return db.query.camera.findFirst({ where: and(eq(camera.id, cameraId), eq(camera.userId, userId)) });
}

export async function streamRelayUrl(userId: string) {
  const { streamRelayUrl } = await getPreferences(userId);
  return streamRelayUrl ?? process.env.STREAM_RELAY_URL ?? "http://localhost:1984";
}

export interface SceneRun {
  ran: number;
  failed: { name: string; error: string }[];
}

/** Runs every step at once; a device that refuses does not stop the others. */
export async function runScene(userId: string, sceneId: string): Promise<SceneRun | null> {
  const row = await db.query.scene.findFirst({ where: and(eq(scene.id, sceneId), eq(scene.userId, userId)) });
  if (!row) return null;
  const home = await loadHome(userId);
  const devices = new Map(home.devices.map(device => [device.id, device]));
  const steps = row.actions.filter(action => devices.has(action.deviceId));
  const results = await Promise.allSettled(steps.map(action => runCommand(userId, action.deviceId, action.command, `the ${row.name} scene`)));
  return {
    ran: results.filter(result => result.status === "fulfilled").length,
    failed: results.flatMap((result, index) => result.status === "rejected" ? [{ name: devices.get(steps[index].deviceId)?.name ?? "A device", error: readableError(result.reason) }] : []),
  };
}
