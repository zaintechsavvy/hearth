import { deviceId, type Device, type DeviceCommand } from "@/lib/devices/types";
import "server-only";
import { eq } from "drizzle-orm";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { db } from "@/lib/db";
import { demoState } from "@/lib/db/schema";
import { DEMO_CAMERA_PICTURES, DEMO_VACUUM_AREAS, demoHistory, demoQueue, runDemoCommand, seedDemoHomeDevices, seedDemoState, simulateDemo, type DemoState } from "./demo-simulation";
import type { DeviceList, HistoryPoint, Provider } from "./types";

interface DemoHome extends DemoState {
  /** The saved row this copy matches; a higher one in the database means another instance changed the home. */
  version: number;
  listeners: Set<() => void>;
  timer?: ReturnType<typeof setInterval>;
}

const registry = globalThis as unknown as { hearthDemoHomes?: Map<string, DemoHome> };
const homes = registry.hearthDemoHomes ??= new Map();

/** How often a watched demo home advances its simulation and pushes the result. */
const TICK_MS = 5000;

function notify(home: DemoHome) {
  for (const listener of home.listeners) listener();
}

/** Device maps already filled in from the seed. */
const filled = new WeakSet<Map<string, Device>>();

export class DemoProvider implements Provider {
  constructor(private readonly integrationId: string) {}

  private seed(): DemoHome {
    return { ...seedDemoState(this.integrationId), version: 0, listeners: new Set() };
  }

  /** This instance's copy of the home, refreshed from the database when another instance saved a newer one. */
  private async home() {
    let home = homes.get(this.integrationId);
    if (!home) homes.set(this.integrationId, home = this.seed());
    const [row] = await db.select().from(demoState).where(eq(demoState.integrationId, this.integrationId)).catch(() => []);
    if (row && row.version > home.version) {
      home.devices = new Map(row.devices.map(device => [device.id, device]));
      home.lists = new Map(Object.entries(row.lists));
      home.moving = new Map(Object.entries(row.moving));
      home.updatedAt = row.updatedAt.getTime();
      home.version = row.version;
    }
    this.fillIn(home);
    simulateDemo(home, Date.now());
    return home;
  }

  /** A home saved, or kept in memory, before a device gained new details takes them from the seed, so it never lacks one. */
  private fillIn(home: DemoHome) {
    if (filled.has(home.devices)) return;
    const seeded = new Map(seedDemoHomeDevices(this.integrationId).map(device => [device.id, device]));
    for (const [id, seed] of seeded) {
      const device = home.devices.get(id);
      // A thermostat saved before its fan could be timed takes the seed's fan, which has the on mode a timer needs.
      const fan = seed.kind === "thermostat" && device?.kind === "thermostat" && !device.fanTimer ? { fanMode: seed.fanMode, fanModes: seed.fanModes } : {};
      home.devices.set(id, device ? { ...seed, ...device, ...fan, ...("can" in seed && "can" in device ? { can: { ...seed.can, ...device.can } } : {}) } as Device : seed);
    }
    filled.add(home.devices);
  }

  private async save(home: DemoHome) {
    home.version += 1;
    const values = { devices: [...home.devices.values()], lists: Object.fromEntries(home.lists), moving: Object.fromEntries(home.moving), updatedAt: new Date(home.updatedAt), version: home.version };
    await db.insert(demoState).values({ integrationId: this.integrationId, ...values })
      .onConflictDoUpdate({ target: demoState.integrationId, set: values }).catch(() => {});
  }

  async check() {}

  subscribe(onChange: () => void) {
    let home = homes.get(this.integrationId);
    if (!home) homes.set(this.integrationId, home = this.seed());
    const watched = home;
    watched.listeners.add(onChange);
    watched.timer ??= setInterval(async () => {
      const before = JSON.stringify([...watched.devices.values()]);
      const version = watched.version;
      await this.home();
      if (JSON.stringify([...watched.devices.values()]) === before) return;
      if (watched.version === version) await this.save(watched);
      notify(watched);
    }, TICK_MS);
    return () => {
      watched.listeners.delete(onChange);
      if (watched.listeners.size === 0 && watched.timer) {
        clearInterval(watched.timer);
        watched.timer = undefined;
      }
    };
  }

  async history(nativeId: string, from: Date, to: Date): Promise<HistoryPoint[] | null> {
    return demoHistory((await this.home()).devices.get(deviceId(this.integrationId, nativeId)), from, to);
  }

  async listDevices(): Promise<DeviceList> {
    return { devices: [...(await this.home()).devices.values()], unsupported: {} };
  }

  async todoItems(nativeId: string) {
    return (await this.home()).lists.get(deviceId(this.integrationId, nativeId)) ?? [];
  }

  async mediaQueue(nativeId: string) {
    return demoQueue((await this.home()).devices.get(deviceId(this.integrationId, nativeId)));
  }

  async vacuumAreas() {
    return DEMO_VACUUM_AREAS;
  }

  /** The demo's cameras show a still from the samples Hearth ships with; they have no video to stream. */
  async camera(nativeId: string) {
    const file = DEMO_CAMERA_PICTURES[nativeId];
    if (!file) return new Response(null, { status: 404 });
    const picture = await readFile(join(process.cwd(), "public", "samples", file));
    return new Response(new Uint8Array(picture), { headers: { "Content-Type": "image/jpeg" } });
  }

  async execute(nativeId: string, command: DeviceCommand) {
    const home = await this.home();
    await new Promise(resolve => setTimeout(resolve, 180));
    runDemoCommand(home, this.integrationId, nativeId, command);
    await this.save(home);
    notify(home);
  }
}
