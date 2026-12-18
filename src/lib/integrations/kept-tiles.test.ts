import { PGlite } from "@electric-sql/pglite";
import { eq } from "drizzle-orm";
import { drizzle } from "drizzle-orm/pglite";
import { migrate } from "drizzle-orm/pglite/migrator";
import { beforeEach, describe, expect, it, vi } from "vitest";
import * as schema from "@/lib/db/schema";

const { automation, deviceOverride, integration, preference, removedIntegration, scene, user } = schema;
const db = drizzle(new PGlite(), { schema });
await migrate(db, { migrationsFolder: "drizzle" });

vi.mock("@/lib/db", () => ({ db }));
vi.mock("next/cache", () => ({ revalidatePath: vi.fn() }));
vi.mock("@/lib/action-helpers", () => ({ OK: { ok: true }, firstIssue: () => "", ownerOnly: async () => null, authed: (run: (homeId: string) => unknown) => run("home") }));

const { adoptKeptTiles } = await import("./kept-tiles");
const { removeIntegration, saveLayout } = await import("@/lib/actions");

const connect = (id: string, kind: "home-assistant" | "matter" = "home-assistant") => db.insert(integration).values({ id, userId: "home", kind, name: id, config: "sealed" });
const forget = (id: string, kind: "home-assistant" | "matter" = "home-assistant") => db.insert(removedIntegration).values({ id, homeId: "home", kind, removedAt: new Date() });
const saved = () => db.query.preference.findFirst({ where: eq(preference.userId, "home") }).then(row => row!);

beforeEach(async () => {
  await db.delete(user);
  await db.insert(user).values({ id: "home", name: "Home", email: "home@hearth.test" });
  await db.insert(preference).values({
    userId: "home",
    layout: [{ id: "t1", kind: "light", link: "old:light.desk", size: "2x1" }, { id: "t2", kind: "clock", link: null, size: "2x1" }],
    pages: [
      { id: "home", name: "Home", layout: [{ id: "t1", kind: "light", link: "old:light.desk", size: "2x1" }, { id: "t2", kind: "clock", link: null, size: "2x1" }] },
      { id: "page-2", name: "Upstairs", layout: [{ id: "old:fan.bedroom", size: "2x1" }, { id: "t3", kind: "switch", link: "matter:1", size: "2x1", options: { hold: "device:old:light.desk" } }] },
    ],
  });
  await db.insert(deviceOverride).values([{ userId: "home", deviceId: "old:light.desk", name: "Desk" }, { userId: "home", deviceId: "old:binary_sensor.bell", camera: "old:camera.porch" }]);
  await db.insert(scene).values({ id: "s1", userId: "home", name: "Night", actions: [{ deviceId: "old:light.desk", command: { type: "power", on: false } }] });
  await db.insert(automation).values({ id: "a1", userId: "home", name: "Dusk", trigger: { type: "sun", event: "sunset", offset: 0, days: [] }, actions: [{ type: "device", deviceId: "old:light.desk", command: { type: "power", on: true } }] });
});

describe("removeIntegration", () => {
  it("keeps the connection's tiles and device names, and remembers its kind", async () => {
    await connect("old");
    expect(await removeIntegration("old")).toEqual({ ok: true });
    const { layout, pages } = await saved();
    expect(layout.map(tile => tile.id)).toEqual(["t1", "t2"]);
    expect(pages[1].layout.map(tile => tile.id)).toEqual(["old:fan.bedroom", "t3"]);
    expect((await db.select().from(deviceOverride)).map(row => row.deviceId).sort()).toEqual(["old:binary_sensor.bell", "old:light.desk"]);
    expect(await db.select({ id: removedIntegration.id, kind: removedIntegration.kind }).from(removedIntegration)).toEqual([{ id: "old", kind: "home-assistant" }]);
  });
});

describe("saveLayout", () => {
  it("keeps tiles of a removed connection that the editor never saw", async () => {
    expect(await saveLayout([{ id: "t2", kind: "clock", link: null, size: "2x2" }], "home")).toEqual({ ok: true });
    expect((await saved()).pages[0].layout).toEqual([{ id: "t2", kind: "clock", link: null, size: "2x2" }, { id: "t1", kind: "light", link: "old:light.desk", size: "2x1" }]);
  });
});

describe("adoptKeptTiles", () => {
  it("moves the one removed connection's tiles, device names, scenes, and automations to the new one", async () => {
    await forget("old");
    await connect("new");
    await adoptKeptTiles("home", "new", "home-assistant");
    const { layout, pages } = await saved();
    expect(layout[0].kind !== undefined && layout[0].link).toBe("new:light.desk");
    expect(pages[0].layout[0].kind !== undefined && pages[0].layout[0].link).toBe("new:light.desk");
    expect(pages[1].layout[0].id).toBe("new:fan.bedroom");
    expect(pages[1].layout[1].kind !== undefined && pages[1].layout[1].options?.hold).toBe("device:new:light.desk");
    expect((await db.select().from(deviceOverride)).map(row => [row.deviceId, row.name, row.camera]).sort()).toEqual([["new:binary_sensor.bell", null, "new:camera.porch"], ["new:light.desk", "Desk", null]]);
    expect((await db.select().from(scene))[0].actions[0].deviceId).toBe("new:light.desk");
    expect(JSON.stringify((await db.select().from(automation))[0].actions)).toContain("new:light.desk");
    expect(await db.select().from(removedIntegration)).toEqual([]);
  });

  it("leaves everything when more than one removed connection of that kind has tiles", async () => {
    await db.update(preference).set({ layout: [{ id: "t1", kind: "light", link: "old:light.desk", size: "2x1" }, { id: "t4", kind: "light", link: "older:light.hall", size: "2x1" }] });
    await forget("old");
    await forget("older");
    await connect("new");
    await adoptKeptTiles("home", "new", "home-assistant");
    expect(JSON.stringify(await saved())).not.toContain("new:");
    expect((await db.select().from(deviceOverride)).every(row => row.deviceId.startsWith("old:"))).toBe(true);
  });

  it("ignores removed connections of another kind", async () => {
    await forget("old", "matter");
    await connect("new");
    await adoptKeptTiles("home", "new", "home-assistant");
    expect(JSON.stringify(await saved())).not.toContain("new:");
  });
});
