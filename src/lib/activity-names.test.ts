import { PGlite } from "@electric-sql/pglite";
import { eq } from "drizzle-orm";
import { drizzle } from "drizzle-orm/pglite";
import { migrate } from "drizzle-orm/pglite/migrator";
import { beforeEach, describe, expect, it, vi } from "vitest";
import * as schema from "@/lib/db/schema";
import type { Device } from "@/lib/devices/types";
import type { LogbookEntry } from "@/lib/integrations/types";

const { activity, deviceOverride, integration, preference, user } = schema;
const db = drizzle(new PGlite(), { schema });
await migrate(db, { migrationsFolder: "drizzle" });

const lamp: Device = { kind: "light", id: "ha:light.lamp_2", integrationId: "ha", name: "Hue lamp 2", room: "Den", available: true, on: true, dimmable: false, brightness: 100, supportsColor: false, color: null, colorMode: null, temperatureRange: null, temperature: null };
let logbook: LogbookEntry[] = [];

vi.mock("@/lib/db", () => ({ db }));
vi.mock("next/cache", () => ({ revalidatePath: vi.fn() }));
vi.mock("@/lib/action-helpers", () => ({ OK: { ok: true }, firstIssue: () => "", ownerOnly: async () => null, authed: (run: (homeId: string) => unknown) => run("home") }));
vi.mock("@/lib/doorbell", () => ({ RING_MATCH_MS: 0, ringPicturesBetween: async () => [] }));
vi.mock("@/lib/integrations/registry", () => ({ createProvider: () => ({ listDevices: async () => ({ devices: [lamp], unsupported: {} }), logbook: async () => logbook }) }));

const { activityPage } = await import("./activity-feed");
const { updateDevice } = await import("@/lib/actions");
const { loadHome } = await import("@/lib/home");

const names = async () => (await activityPage("home", { before: null, category: null, room: null })).entries.map(entry => entry.name);
const tiles = async () => (await db.query.preference.findFirst({ where: eq(preference.userId, "home") }))!.pages.flatMap(page => page.layout);

beforeEach(async () => {
  await db.delete(user);
  await db.insert(user).values({ id: "home", name: "Home", email: "home@hearth.test" });
  await db.insert(integration).values({ id: "ha", userId: "home", kind: "home-assistant", name: "Home Assistant", config: "sealed" });
  const layout = [{ id: "t1", kind: "light" as const, link: lamp.id, size: "2x1" as const, label: "Reading lamp" }];
  await db.insert(preference).values({ userId: "home", layout, pages: [{ id: "home", name: "Home", layout }] });
  const now = Date.now();
  await db.insert(activity).values({ userId: "home", at: new Date(now - 60 * 60_000), deviceId: lamp.id, name: "Hue lamp 2", room: "Den", what: "turned off", category: "lights", tone: "info", by: "Sam" });
  logbook = [{ at: new Date(now - 5 * 60_000), nativeId: "light.lamp_2", name: "Hue lamp 2", what: "turned on", by: null, via: "at the device" }];
});

describe("a device renamed on its tile", () => {
  it("goes by the tile's name in Activity, for lines Hearth kept and lines from the integration's logbook", async () => {
    expect(await names()).toEqual(["Reading lamp", "Reading lamp"]);
    const device = (await loadHome("home")).devices[0];
    expect(device.name).toBe("Reading lamp");
    expect(device.sourceName).toBe("Hue lamp 2");
  });

  it("keeps its new name everywhere once renamed again, and its tiles stop carrying a name of their own", async () => {
    await updateDevice(lamp.id, { name: "Desk lamp" });
    expect((await tiles())[0]).not.toHaveProperty("label");
    expect(await names()).toEqual(["Desk lamp", "Desk lamp"]);
  });

  it("goes back to the integration's name when the name is cleared", async () => {
    await updateDevice(lamp.id, { name: null });
    expect(await db.query.deviceOverride.findFirst({ where: eq(deviceOverride.deviceId, lamp.id) })).toBeUndefined();
    expect(await names()).toEqual(["Hue lamp 2", "Hue lamp 2"]);
  });
});
