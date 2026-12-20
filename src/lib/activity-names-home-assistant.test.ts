import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { PGlite } from "@electric-sql/pglite";
import { drizzle } from "drizzle-orm/pglite";
import { migrate } from "drizzle-orm/pglite/migrator";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { WebSocketServer } from "ws";
import * as schema from "@/lib/db/schema";
import type { Device } from "@/lib/devices/types";

const { activity, integration, preference, user } = schema;
const db = drizzle(new PGlite(), { schema });
await migrate(db, { migrationsFolder: "drizzle" });

vi.stubEnv("BETTER_AUTH_SECRET", "test-secret-for-activity-names-home-assistant");
vi.stubEnv("SUPERVISOR_TOKEN", "supervisor-token");
vi.mock("@/lib/db", () => ({ db }));
vi.mock("next/cache", () => ({ revalidatePath: vi.fn() }));
vi.mock("@/lib/action-helpers", () => ({ OK: { ok: true }, firstIssue: () => "", ownerOnly: async () => null, authed: (run: (homeId: string) => unknown) => run("home") }));
vi.mock("@/lib/doorbell", () => ({ RING_MATCH_MS: 0, ringPicturesBetween: async () => [] }));

const { seal } = await import("@/lib/crypto");
const { activityPage } = await import("./activity-feed");
const { updateDevice, saveLayout } = await import("@/lib/actions");
const { recordAppleHome } = await import("./apple-home-activity");
const { appleHomeKey } = await import("@/lib/dashboard/apple-home");
const { logActivity } = await import("@/lib/monitor/activity");
const { noteCommand } = await import("@/lib/monitor/attribution");

/** Home Assistant as the add-on reaches it through the Supervisor: REST and WebSocket under `/core`, with the Supervisor's token. */
const states = [
  { entity_id: "light.hue_lamp_2", state: "on", attributes: { friendly_name: "Hue lamp 2", supported_color_modes: ["onoff"] } },
  { entity_id: "switch.kitchen_plug", state: "off", attributes: { friendly_name: "Kitchen plug" } },
  { entity_id: "fan.ceiling_fan", state: "on", attributes: { friendly_name: "Ceiling fan" } },
  { entity_id: "fan.bedroom_ceiling", state: "on", attributes: { friendly_name: "Bedroom ceiling fan" } },
];
const areas: Record<string, string> = { "light.hue_lamp_2": "Den", "switch.kitchen_plug": "Kitchen", "fan.ceiling_fan": "Primary bedroom", "fan.bedroom_ceiling": "Upstairs" };
/** The fan is in Home Assistant through HomeKit Controller, so its device carries the accessory's serial number. */
const entityRegistry = [
  { entity_id: "light.hue_lamp_2", device_id: "d-lamp", name: null, original_name: "Hue lamp 2", has_entity_name: false, entity_category: null, hidden_by: null, platform: "hue" },
  { entity_id: "fan.ceiling_fan", device_id: "d-fan", name: null, original_name: "Ceiling fan", has_entity_name: false, entity_category: null, hidden_by: null, platform: "homekit_controller" },
];
const deviceRegistry = [
  { id: "d-lamp", name: "Hue lamp 2", name_by_user: null, serial_number: null, manufacturer: "Signify", model: "LCA001" },
  { id: "d-fan", name: "Acme Fan-88412", name_by_user: null, serial_number: "SN-88412", manufacturer: "Acme", model: "F2" },
];
let logbook: { when: number; entity_id: string; name: string; state: string; context_user_id?: string; context_event_type?: string; context_domain?: string }[] = [];
/** Home Assistant's users: the Supervisor, whose token Hearth uses, and two people, one with no person entity. */
const users = [
  { id: "supervisor", name: "Supervisor", system_generated: true },
  { id: "u-alex", name: "Alex", system_generated: false },
];

const http = createServer((request, response) => {
  let body = "";
  request.on("data", chunk => (body += chunk));
  request.on("end", () => {
    if (request.headers.authorization !== "Bearer supervisor-token") return response.writeHead(401).end();
    const path = request.url?.replace(/^\/core/, "").split("?")[0];
    if (path === "/api/template") return response.end(String(JSON.parse(body).template).includes("area_name") ? states.map(state => `${state.entity_id}\t${areas[state.entity_id]}`).join("\n") : "");
    if (path === "/api/config") return response.end(JSON.stringify({ unit_system: { temperature: "°C" } }));
    if (path === "/api/states") return response.end(JSON.stringify(states));
    if (path?.startsWith("/api/logbook/")) return response.end(JSON.stringify(logbook));
    response.writeHead(404).end();
  });
});
const sockets = new WebSocketServer({ server: http, path: "/core/api/websocket" });
sockets.on("connection", socket => {
  socket.send(JSON.stringify({ type: "auth_required" }));
  socket.on("message", raw => {
    const message = JSON.parse(String(raw));
    const answer = (result: unknown) => socket.send(JSON.stringify({ id: message.id, type: "result", success: true, result }));
    if (message.type === "auth") return socket.send(JSON.stringify({ type: message.access_token === "supervisor-token" ? "auth_ok" : "auth_invalid" }));
    if (message.type === "get_states") return answer(states);
    if (message.type === "get_config") return answer({ unit_system: { temperature: "°C" } });
    if (message.type === "logbook/get_events") return answer(logbook.filter(row => message.entity_ids.includes(row.entity_id)));
    if (message.type === "ping") return socket.send(JSON.stringify({ id: message.id, type: "pong" }));
    if (message.type === "config/entity_registry/list") return answer(entityRegistry);
    if (message.type === "config/device_registry/list") return answer(deviceRegistry);
    if (message.type === "config/auth/list") return answer(users);
    answer(message.type.endsWith("/list") ? [] : null);
  });
});

const connection = "supervisor-home";
const lamp = `${connection}:light.hue_lamp_2`;
/** How the Hearth app links an Apple Home accessory, which Home Assistant also has through its HomeKit integration. */
const applePlug = "homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:1A2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Kitchen%20plug&room=Kitchen&home=Home";
/** The same fan in Apple Home, under another name and room: only its serial number ties it to Home Assistant's. */
const appleFan = "homekit:7A1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:2B2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Bedroom%20fan&room=Bedroom&home=Home&serial=SN-88412&maker=Acme&model=F2";
const fanId = `${connection}:fan.ceiling_fan`;
/** A garage door only Apple Home has, as two phones link it: HomeKit gives each phone its own ids. */
const garageHere = "homekit:8A1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:3C2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Garage%20door&room=Garage&home=Home&serial=GD-1";
const garageThere = "homekit:9A1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:4D2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Garage%20door&room=Garage&home=Home&serial=GD-1";
const member = { homeId: "home", user: { id: "home", name: "Sam Lee", email: "home@hearth.test" } };
const garage = (link: string, state: "open" | "closed", mine?: boolean) => recordAppleHome(member, { link, name: "Garage door", room: "Garage", kind: "garage", state, mine });

const lines = async () => (await activityPage("home", { before: null, category: null, room: null })).entries.map(entry => `${entry.name} ${entry.what}`);

beforeAll(async () => {
  await new Promise<void>(resolve => http.listen(0, "127.0.0.1", resolve));
});

afterAll(() => {
  sockets.close();
  http.close();
});

beforeEach(async () => {
  await db.delete(user);
  await db.insert(user).values({ id: "home", name: "Home", email: "home@hearth.test" });
  const url = `http://127.0.0.1:${(http.address() as AddressInfo).port}/core`;
  await db.insert(integration).values({ id: connection, userId: "home", kind: "home-assistant", name: "Home Assistant", config: seal({ kind: "home-assistant", url, supervisor: true }) });
  await db.insert(preference).values({ userId: "home", layout: [], pages: [] });
  const now = Date.now() / 1000;
  logbook = [
    { when: now - 120, entity_id: "light.hue_lamp_2", name: "Hue lamp 2", state: "on" },
    { when: now - 60, entity_id: "switch.kitchen_plug", name: "Kitchen plug", state: "on" },
  ];
  await db.insert(activity).values({ userId: "home", at: new Date((now - 3600) * 1000), deviceId: lamp, name: "Hue lamp 2", room: "Den", what: "turned off", category: "lights", tone: "info", by: "Sam" });
});

describe("Activity on the Home Assistant the add-on runs inside", () => {
  it("names a device renamed in Hearth by its new name, in Home Assistant's logbook and in lines Hearth kept", async () => {
    expect(await updateDevice(lamp, { name: "Reading lamp" })).toEqual({ ok: true });
    expect(await lines()).toEqual(["Kitchen plug turned on", "Reading lamp turned on", "Reading lamp turned off"]);
  });

  it("names Home Assistant's twin of an Apple Home device by the name its Apple Home tile was given", async () => {
    expect(await saveLayout([{ id: "t1", kind: "switch", link: applePlug, size: "2x1", label: "Coffee maker" }], "home")).toEqual({ ok: true });
    expect(await lines()).toEqual(["Coffee maker turned on", "Hue lamp 2 turned on", "Hue lamp 2 turned off"]);
  });

  it("names the twin Home Assistant has under another name by its Apple Home tile, matched by serial number, in its logbook and in lines Hearth kept", async () => {
    const now = Date.now() / 1000;
    logbook.push({ when: now - 30, entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "on" });
    await db.insert(activity).values({ userId: "home", at: new Date((now - 1800) * 1000), deviceId: fanId, name: "Ceiling fan", room: "Primary bedroom", what: "turned off", category: "lights", tone: "info", by: "Sam" });
    expect(await saveLayout([{ id: "t1", kind: "fan", link: appleFan, size: "2x1", label: "Zain's fan" }], "home")).toEqual({ ok: true });
    const shown = await lines();
    expect(shown).toContain("Zain's fan turned on");
    expect(shown).toContain("Zain's fan turned off");
    expect(shown.some(line => line.startsWith("Ceiling fan"))).toBe(false);
  });

  it("names the device picked by hand on an Apple Home tile, and none when None is picked", async () => {
    const unknownPlug = applePlug.replace("Kitchen%20plug", "Coffee").replace("room=Kitchen", "room=Office");
    expect(await saveLayout([{ id: "t1", kind: "switch", link: unknownPlug, size: "2x1", label: "Coffee maker", options: { twin: `${connection}:switch.kitchen_plug` } }], "home")).toEqual({ ok: true });
    expect(await lines()).toContain("Coffee maker turned on");
    expect(await saveLayout([{ id: "t1", kind: "switch", link: applePlug, size: "2x1", label: "Coffee maker", options: { twin: "" } }], "home")).toEqual({ ok: true });
    expect(await lines()).toContain("Kitchen plug turned on");
  });

  it("writes down a change the app saw on an Apple Home device once, however many phones report it, crediting the one who made it", async () => {
    expect(await garage(garageHere, "open")).toEqual({ ok: true, recorded: true });
    expect(await garage(garageThere, "open", true)).toEqual({ ok: true, recorded: false });
    expect(await garage(garageThere, "closed")).toEqual({ ok: true, recorded: true });
    const page = await activityPage("home", { before: null, category: null, room: null });
    const opened = page.entries.find(entry => entry.name === "Garage door" && entry.what === "opened");
    expect(opened).toMatchObject({ room: "Garage", by: "Sam", category: "doors", tone: "warning" });
    expect(page.entries.filter(entry => entry.name === "Garage door")).toHaveLength(2);
  });

  it("names an Apple Home device's lines by its tile, and leaves out a tile kept out of Activity", async () => {
    await garage(garageHere, "open");
    expect(await saveLayout([{ id: "t1", kind: "cover", link: garageThere, size: "2x1", label: "Big door" }], "home")).toEqual({ ok: true });
    expect(await lines()).toContain("Big door opened");
    expect(await saveLayout([{ id: "t1", kind: "cover", link: garageThere, size: "2x1", label: "Big door", options: { quiet: true } }], "home")).toEqual({ ok: true });
    expect(await garage(garageHere, "closed")).toEqual({ ok: true, recorded: false });
    expect((await lines()).some(line => line.startsWith("Big door") || line.startsWith("Garage door"))).toBe(false);
  });

  it("leaves out an Apple Home device on no tile once it is muted by the key its changes are written under", async () => {
    const key = appleHomeKey(garageHere)!;
    expect(await updateDevice(key, { quiet: true })).toEqual({ ok: true });
    expect(await garage(garageHere, "closed")).toEqual({ ok: true, recorded: false });
    expect((await lines()).some(line => line.startsWith("Garage door"))).toBe(false);
  });

  describe("an Apple Home tile renamed and given an icon in Hearth, for a device Home Assistant calls something else", () => {
    const bedroomFan = `${connection}:fan.bedroom_ceiling`;
    const tile = (link: string, options?: { twin?: string }) => saveLayout([{ id: "t1", kind: "fan", link, size: "2x1", label: "Zain's fan", icon: "wind", ...(options ? { options } : {}) }], "home");
    const report = (link: string) => recordAppleHome(member, { link, name: "Fan", room: "Bedroom", kind: "fan", state: "on", mine: true });
    const fanLines = async () => (await activityPage("home", { before: null, category: null, room: null })).entries.filter(entry => entry.what === "turned on" && /fan/i.test(entry.name));
    const base = "homekit:5A1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:5B2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Fan&room=Bedroom&home=Home";

    beforeEach(() => {
      logbook.push({ when: Date.now() / 1000 - 2, entity_id: "fan.bedroom_ceiling", name: "Bedroom ceiling fan", state: "on" });
      logbook.push({ when: Date.now() / 1000 - 40, entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "on" });
    });

    const expectOneLine = async (deviceId: string) => {
      const shown = (await fanLines()).filter(entry => Date.now() - Date.parse(entry.at) < 20_000);
      expect(shown.map(entry => ({ name: entry.name, icon: entry.icon, deviceId: entry.deviceId }))).toEqual([{ name: "Zain's fan", icon: "wind", deviceId }]);
    };

    it("matches it by the name HomeKit Bridge gave the accessory, the entity's, and shows one line under the tile's name and icon", async () => {
      const link = `${base}&own=Bedroom%20ceiling%20fan&maker=Home%20Assistant%20Fan&model=Fan`;
      expect(await tile(link)).toEqual({ ok: true });
      expect(await report(link)).toEqual({ ok: true, recorded: true });
      await expectOneLine(bedroomFan);
    });

    it("matches it by the name the accessory gives itself, which HomeKit Controller gives the device in Home Assistant's registry", async () => {
      const link = `${base}&own=Acme%20Fan-88412&maker=Acme&model=F2`;
      expect(await tile(link)).toEqual({ ok: true });
      expect(await report(link)).toEqual({ ok: true, recorded: true });
      const shown = (await fanLines()).map(entry => ({ name: entry.name, icon: entry.icon, deviceId: entry.deviceId }));
      expect(shown).toContainEqual({ name: "Zain's fan", icon: "wind", deviceId: fanId });
      expect(shown.some(entry => entry.name === "Ceiling fan")).toBe(false);
    });

    it("matches it by HomeKit Bridge's serial number, the entity's id, in a link that carries one", async () => {
      const link = `${base}&serial=fan.bedroom_ceiling&maker=Home%20Assistant&model=Fan`;
      expect(await tile(link)).toEqual({ ok: true });
      await expectOneLine(bedroomFan);
      expect(await report(link)).toEqual({ ok: true, recorded: false });
      await expectOneLine(bedroomFan);
      expect((await fanLines())[0].by).toBe("Sam");
    });

    it("matches it by the accessory's serial number in Home Assistant's device registry, in a link that carries one", async () => {
      expect(await tile(appleFan)).toEqual({ ok: true });
      expect(await report(appleFan)).toEqual({ ok: true, recorded: true });
      const shown = (await fanLines()).map(entry => ({ name: entry.name, icon: entry.icon, deviceId: entry.deviceId }));
      expect(shown).toContainEqual({ name: "Zain's fan", icon: "wind", deviceId: fanId });
      expect(shown.some(entry => entry.name === "Ceiling fan")).toBe(false);
    });

    it("takes the device picked by hand when the link has no serial number", async () => {
      expect(await tile(base, { twin: bedroomFan })).toEqual({ ok: true });
      expect(await report(base)).toEqual({ ok: true, recorded: true });
      await expectOneLine(bedroomFan);
    });

    it("tells a change the app and Home Assistant both saw once, under the tile's name, when no twin is found", async () => {
      expect(await tile(base)).toEqual({ ok: true });
      expect(await report(base)).toEqual({ ok: true, recorded: true });
      const shown = (await fanLines()).filter(entry => Date.now() - Date.parse(entry.at) < 20_000);
      expect(shown.map(entry => ({ name: entry.name, icon: entry.icon, by: entry.by }))).toEqual([{ name: "Zain's fan", icon: "wind", by: "Sam" }]);
    });
  });

  it("writes a change to an Apple Home device with a twin under the twin, from Apple Home", async () => {
    expect(await recordAppleHome(member, { link: appleFan, name: "Bedroom fan", room: "Bedroom", kind: "fan", state: "off" })).toEqual({ ok: true, recorded: true });
    expect((await db.select().from(activity)).find(row => row.what === "turned off" && row.deviceId === fanId)).toMatchObject({ source: "apple-home", by: null });
    expect(await recordAppleHome(member, { link: appleFan, name: "Bedroom fan", kind: "fan", state: "open" })).toMatchObject({ ok: false });
  });

  describe("an Apple Home tile whose accessory Home Assistant has as a twin", () => {
    const link = "homekit:5A1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:5B2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Fan&room=Bedroom&home=Home&own=Acme%20Fan-88412&maker=Acme&model=F2";
    const ago = (seconds: number) => Date.now() / 1000 - seconds;
    const tile = (options?: { quiet: boolean }) => saveLayout([{ id: "t1", kind: "fan", link, size: "2x1", label: "Bedroom fan", icon: "wind", ...(options ? { options } : {}) }], "home");
    const report = (state: "on" | "off", mine?: boolean, now?: Date) => recordAppleHome(member, { link, name: "Fan", room: "Bedroom", kind: "fan", state, mine }, now);
    const fanLines = async () => (await activityPage("home", { before: null, category: null, room: null })).entries.filter(entry => entry.deviceId === fanId);

    beforeEach(async () => {
      expect(await tile()).toEqual({ ok: true });
    });

    it("keeps the twin's lines and the app's out of Activity, past and new, once the tile is kept out of it", async () => {
      logbook.push({ when: ago(300), entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "on" });
      await report("off");
      expect(await fanLines()).not.toHaveLength(0);
      expect(await tile({ quiet: true })).toEqual({ ok: true });
      expect(await report("on")).toEqual({ ok: true, recorded: false });
      logbook.push({ when: ago(1), entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "on" });
      expect(await fanLines()).toEqual([]);
      expect((await lines()).some(line => /fan/i.test(line))).toBe(false);
    });

    it("tells a change the app saw and Home Assistant read a minute later once, under the tile's name, from Apple Home", async () => {
      await report("on", false, new Date(Date.now() - 50_000));
      logbook.push({ when: ago(5), entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "on" });
      expect((await fanLines()).map(entry => ({ name: entry.name, what: entry.what, source: entry.source, icon: entry.icon }))).toEqual([{ name: "Bedroom fan", what: "turned on", source: "apple-home", icon: "wind" }]);
    });

    it("tells turning it on and off from the app as both, though Home Assistant only read it off", async () => {
      await report("on", true, new Date(Date.now() - 8000));
      await report("off", true, new Date(Date.now() - 4000));
      logbook.push({ when: ago(2), entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "off" });
      expect((await fanLines()).map(entry => ({ what: entry.what, by: entry.by, source: entry.source, steps: entry.group?.map(step => step.what) }))).toEqual([{ what: "turned on and off", by: "Sam", source: "apple-home", steps: ["turned off", "turned on"] }]);
    });

    it("keeps an earlier line Home Assistant has of turning it on beside the off Hearth saw a few seconds later", async () => {
      logbook.push({ when: ago(6), entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "on", context_user_id: "u-alex", context_event_type: "call_service" });
      logbook.push({ when: ago(3), entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "off", context_user_id: "u-alex", context_event_type: "call_service" });
      await db.insert(activity).values({ userId: "home", at: new Date(ago(3) * 1000), deviceId: fanId, name: "Ceiling fan", room: null, what: "turned off", category: "lights", tone: "info", by: null });
      expect((await fanLines()).map(entry => ({ what: entry.what, by: entry.by, source: entry.source }))).toEqual([{ what: "turned on and off", by: "Alex", source: "home-assistant" }]);
    });

    it("files a line the app wrote before the twin was found under the twin, once", async () => {
      await saveLayout([{ id: "t1", kind: "fan", link: link.replace(/&own=[^&]+/, ""), size: "2x1", label: "Bedroom fan" }], "home");
      expect(await report("on", true)).toEqual({ ok: true, recorded: true });
      expect(await tile()).toEqual({ ok: true });
      logbook.push({ when: ago(1), entity_id: "fan.ceiling_fan", name: "Ceiling fan", state: "on" });
      const shown = (await activityPage("home", { before: null, category: null, room: null })).entries.filter(entry => entry.what === "turned on" && /fan/i.test(entry.name));
      expect(shown.map(entry => ({ name: entry.name, deviceId: entry.deviceId, by: entry.by }))).toEqual([{ name: "Bedroom fan", deviceId: fanId, by: "Sam" }]);
    });
  });

  describe("who made a change, and where", () => {
    it("credits a Home Assistant user by name when no person stands for them, and no one for the Supervisor Hearth speaks through", async () => {
      logbook = [
        { when: Date.now() / 1000 - 30, entity_id: "light.hue_lamp_2", name: "Hue lamp 2", state: "off", context_user_id: "u-alex", context_event_type: "call_service" },
        { when: Date.now() / 1000 - 10, entity_id: "switch.kitchen_plug", name: "Kitchen plug", state: "on", context_user_id: "supervisor", context_event_type: "call_service" },
      ];
      const page = await activityPage("home", { before: null, category: null, room: null });
      expect(page.entries.slice(0, 2).map(entry => [entry.name, entry.what, entry.by, entry.source ?? null])).toEqual([
        ["Kitchen plug", "turned on", null, null],
        ["Hue lamp 2", "turned off", "Alex", "home-assistant"],
      ]);
    });

    it("says a change HomeKit Bridge made came from Apple Home", async () => {
      logbook = [{ when: Date.now() / 1000 - 5, entity_id: "light.hue_lamp_2", name: "Hue lamp 2", state: "off", context_event_type: "homekit_state_change", context_domain: "homekit" }];
      expect((await activityPage("home", { before: null, category: null, room: null })).entries[0]).toMatchObject({ what: "turned off", by: null, via: null, source: "apple-home" });
    });

    it("credits a command sent from Hearth to the person who sent it, from Hearth", async () => {
      logbook = [];
      const before = { id: lamp, integrationId: connection, name: "Hue lamp 2", room: "Den", available: true, kind: "light", on: true } as Device;
      noteCommand("home", lamp, "Sam");
      await logActivity({ userId: "home", before: new Map([[lamp, before]]), after: new Map([[lamp, { ...before, on: false } as Device]]), at: new Date(), home: {} as never });
      expect((await activityPage("home", { before: null, category: null, room: null })).entries[0]).toMatchObject({ name: "Hue lamp 2", what: "turned off", by: "Sam", source: "hearth" });
    });

    it("says a change the app saw on an Apple Home device only it has came from Apple Home, by whoever made it", async () => {
      await garage(garageHere, "open", true);
      expect((await activityPage("home", { before: null, category: null, room: null })).entries.find(entry => entry.name === "Garage door")).toMatchObject({ what: "opened", by: "Sam", source: "apple-home" });
    });
  });
});
