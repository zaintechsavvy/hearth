import { describeChange } from "@/lib/activity-diff";
import type { ActivityEntry } from "@/lib/activity-types";
import { sunTimes } from "@/lib/automations/sun";
import { DEFAULT_BEDTIME } from "@/lib/bedtime";
import { DEMO_PLACE, demoTiles } from "@/lib/dashboard/demo-layout";
import { HOME_PAGE_ID, type SavedTile, type TileConfig } from "@/lib/dashboard/layout";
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

/**
 * The signed-out demo's whole home, held in the browser: the simulated devices, the layout, widget items, and any
 * renames. Readers subscribe to it like any external store; every change makes a new snapshot.
 */
export class DemoHome {
  private state: DemoState;
  private layout: SavedTile[];
  private widgets: WidgetItem[] = [];
  private renames = new Map<string, Rename>();
  private activity: ActivityEntry[];
  /** Ids for what the demo makes, counted rather than random: `crypto.randomUUID` is missing on a plain http address. */
  private made = 0;
  private snapshot: HomeSnapshot;
  private listeners = new Set<() => void>();

  constructor(now = Date.now()) {
    this.state = seedDemoState(DEMO_INTEGRATION_ID, now);
    this.layout = demoTiles(tileSources({ devices: [...this.state.devices.values()], cameras: [], scenes: [] }), DEMO_INTEGRATION_ID, []);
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

  saveLayout(tiles: TileConfig[]) {
    this.layout = tiles;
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
      layout: this.layout,
      pages: [{ id: HOME_PAGE_ID, name: "Home", layout: this.layout }],
      rooms: [...new Set(devices.flatMap(device => device.room ? [device.room] : []))].sort((a, b) => a.localeCompare(b)),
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
