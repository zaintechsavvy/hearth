import { describeChange } from "@/lib/activity-diff";
import type { ActivityEntry } from "@/lib/activity-types";
import { sunTimes } from "@/lib/automations/sun";
import { DEFAULT_BEDTIME } from "@/lib/bedtime";
import { DEMO_PLACE, demoTiles } from "@/lib/dashboard/demo-layout";
import { HOME_PAGE_ID, type DashboardPage, type SavedTile, type TileConfig, type TileSize } from "@/lib/dashboard/layout";
import { tileSources } from "@/lib/dashboard/sources";
import { parseDeviceId, type Device, type DeviceCommand } from "@/lib/devices/types";
import type { HomeSnapshot } from "@/lib/home";
import { runDemoCommand, seedDemoState, simulateDemo, type DemoState } from "@/lib/integrations/demo-simulation";
import type { ItemKind, WidgetItem } from "@/lib/widgets/items";

export const DEMO_INTEGRATION_ID = "demo";
const ACTIVITY_KEPT = 40;
const MINUTE = 60_000;

/** Earlier today in the demo home, so Activity has a morning to show before anything is tapped. */
const EARLIER: [native: string, what: string, category: ActivityEntry["category"], minutesAgo: number, by: string | null][] = [
  ["hall-motion", "noticed motion", "sensors", 12, null],
  ["kitchen-pendants", "turned on", "lights", 48, "Alex"],
  ["thermostat", "was set to 22°C", "climate", 95, "Alex"],
  ["front-lock", "locked", "doors", 150, "Alex"],
  ["garage", "closed", "doors", 152, null],
];

type Rename = { name?: string | null; room?: string | null };

const demoTile = (native: string, kind: TileConfig["kind"], size: TileSize): TileConfig => ({ id: `tile-${native}`, kind, link: `${DEMO_INTEGRATION_ID}:${native}`, size });

/** Pages beside Home, as the app's demo has, so the row of places shows pages as well as rooms. */
const DEMO_PAGES: DashboardPage[] = [
  { id: "night", name: "Night", layout: [
    demoTile("front-lock", "lock", "2x2"), demoTile("garage", "cover", "2x2"), demoTile("bedside", "light", "1x2"), demoTile("porch", "light", "1x1"),
    demoTile("bedroom-fan", "fan", "2x1"), demoTile("bedroom-window", "binary_sensor", "2x1"),
  ] },
  { id: "climate", name: "Climate", layout: [
    demoTile("thermostat", "thermostat", "4x3"), demoTile("hall-temp", "sensor", "2x2"), demoTile("bedroom-temp", "sensor", "2x2"),
    demoTile("living-humidity", "sensor", "2x1"), demoTile("bedroom-fan", "fan", "2x1"),
  ] },
];

/**
 * The signed-out demo's whole home, held in the browser: the simulated devices, the layout, widget items, and any
 * renames. Readers subscribe to it like any external store; every change makes a new snapshot.
 */
export class DemoHome {
  private state: DemoState;
  private pages: DashboardPage[];
  /** The rooms in the order they were put in; rooms only the devices name follow, sorted. */
  private rooms: string[] = [];
  private widgets: WidgetItem[] = [];
  private renames = new Map<string, Rename>();
  private activity: ActivityEntry[];
  /** Ids for what the demo makes, counted rather than random: `crypto.randomUUID` is missing on a plain http address. */
  private made = 0;
  private snapshot: HomeSnapshot;
  private listeners = new Set<() => void>();

  constructor(now = Date.now()) {
    this.state = seedDemoState(DEMO_INTEGRATION_ID, now);
    const layout: SavedTile[] = demoTiles(tileSources({ devices: [...this.state.devices.values()], cameras: [], scenes: [] }), DEMO_INTEGRATION_ID, []);
    this.pages = [{ id: HOME_PAGE_ID, name: "Home", layout }, ...DEMO_PAGES];
    this.activity = EARLIER.map(([native, what, category, minutesAgo, by]) => {
      const device = this.state.devices.get(`${DEMO_INTEGRATION_ID}:${native}`);
      return { id: `earlier-${native}`, at: new Date(now - minutesAgo * MINUTE).toISOString(), deviceId: device?.id ?? null, name: device?.name ?? native, room: device?.room ?? null, what, category, tone: "info", by };
    });
    this.snapshot = this.build(now);
  }

  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => { this.listeners.delete(listener); };
  };

  read = () => this.snapshot;

  /** Advances the simulation, telling readers only when something changed. */
  tick(now = Date.now()) {
    const before = new Map(this.state.devices);
    simulateDemo(this.state, now);
    if (this.log(before, null, now)) this.changed(now);
  }

  send(device: Device, command: DeviceCommand, now = Date.now()) {
    simulateDemo(this.state, now);
    const before = new Map(this.state.devices);
    runDemoCommand(this.state, DEMO_INTEGRATION_ID, parseDeviceId(device.id)?.nativeId ?? device.id, command, now);
    this.log(before, "You", now);
    this.changed(now);
  }

  /** The newest changes first, as Activity lists them. */
  recent() {
    return this.activity;
  }

  saveLayout(tiles: TileConfig[], pageId = HOME_PAGE_ID) {
    this.pages = this.pages.map(page => page.id === pageId ? { ...page, layout: tiles } : page);
    this.changed();
  }

  addPage(name: string) {
    const id = `page-${++this.made}`;
    this.pages = [...this.pages, { id, name, layout: [] }];
    this.changed();
    return id;
  }

  renamePage(id: string, name: string) {
    this.pages = this.pages.map(page => page.id === id ? { ...page, name } : page);
    this.changed();
  }

  deletePage(id: string) {
    if (this.pages.length > 1) this.pages = this.pages.filter(page => page.id !== id);
    this.changed();
  }

  movePage(id: string, by: number) {
    const from = this.pages.findIndex(page => page.id === id);
    const to = from + Math.sign(by);
    if (from < 0 || to < 0 || to >= this.pages.length) return;
    const next = [...this.pages];
    [next[from], next[to]] = [next[to], next[from]];
    this.pages = next;
    this.changed();
  }

  addRoom(name: string) {
    this.rooms = [...new Set([...this.snapshot.rooms, name])];
    this.changed();
  }

  /** Renames a room by moving each of its devices, as the server does. */
  renameRoom(from: string, to: string) {
    for (const device of this.snapshot.devices) if (device.room === from) this.renames.set(device.id, { ...this.renames.get(device.id), room: to });
    this.rooms = [...new Set(this.snapshot.rooms.map(room => room === from ? to : room))];
    this.changed();
  }

  removeRoom(name: string) {
    for (const device of this.snapshot.devices) if (device.room === name) this.renames.set(device.id, { ...this.renames.get(device.id), room: "" });
    this.rooms = this.snapshot.rooms.filter(room => room !== name);
    this.changed();
  }

  reorderRooms(order: string[]) {
    this.rooms = [...new Set(order)];
    this.changed();
  }

  rename(deviceId: string, change: Rename) {
    this.renames.set(deviceId, { ...this.renames.get(deviceId), ...change });
    this.changed();
  }

  saveItem(kind: ItemKind, data: unknown, id = `item-${++this.made}`) {
    const exists = this.widgets.some(item => item.id === id);
    this.widgets = exists ? this.widgets.map(item => item.id === id ? { ...item, data: data as WidgetItem["data"] } : item)
      : [...this.widgets, { id, kind, data: data as WidgetItem["data"], position: this.widgets.length, createdAt: new Date().toISOString() } as WidgetItem];
    this.changed();
    return id;
  }

  changeItem(id: string, change: (data: WidgetItem["data"]) => WidgetItem["data"]) {
    this.widgets = this.widgets.map(item => item.id === id ? { ...item, data: change(item.data) } as WidgetItem : item);
    this.changed();
  }

  removeItem(id: string) {
    this.widgets = this.widgets.filter(item => item.id !== id);
    this.changed();
  }

  todoItems(deviceId: string) {
    return this.state.lists.get(deviceId) ?? [];
  }

  /** Notes what changed since `before` in the activity log, and whether anything changed at all. */
  private log(before: Map<string, Device>, by: string | null, now: number) {
    let any = false;
    for (const [id, after] of this.state.devices) {
      const previous = before.get(id);
      if (previous === after || JSON.stringify(previous) === JSON.stringify(after)) continue;
      any = true;
      const change = previous && describeChange(previous, after);
      if (change) this.activity = [{ id: `change-${++this.made}`, at: new Date(now).toISOString(), deviceId: id, name: after.name, room: after.room, by, ...change }, ...this.activity].slice(0, ACTIVITY_KEPT);
    }
    return any;
  }

  private changed(now = Date.now()) {
    this.snapshot = this.build(now);
    for (const listener of this.listeners) listener();
  }

  private build(now: number): HomeSnapshot {
    const devices = [...this.state.devices.values()].map(device => {
      const rename = this.renames.get(device.id);
      if (!rename) return device;
      return { ...device, name: rename.name?.trim() || device.name, room: rename.room === undefined || rename.room === null ? device.room : rename.room || null };
    });
    const sun = sunTimes(new Date(now), DEMO_PLACE.latitude, DEMO_PLACE.longitude);
    return {
      devices,
      integrations: [{ id: DEMO_INTEGRATION_ID, name: "Demo home", kind: "demo", ok: true, error: null, deviceCount: devices.length, unsupported: {} }],
      cameras: [],
      scenes: [],
      layout: this.pages[0].layout,
      pages: this.pages,
      rooms: [...this.rooms, ...[...new Set(devices.flatMap(device => device.room && !this.rooms.includes(device.room) ? [device.room] : []))].sort((a, b) => a.localeCompare(b))],
      widgets: this.widgets,
      openMethod: "hold",
      pinLength: null,
      sun: sun && { sunrise: sun.sunrise.toISOString(), sunset: sun.sunset.toISOString() },
      bedtime: DEFAULT_BEDTIME,
      transitReady: false,
      transitSample: false,
      photoAlbum: false,
      spotifyLinked: false,
      homekitSnapshots: {},
      twins: {},
      appleQuiet: [],
    };
  }
}
