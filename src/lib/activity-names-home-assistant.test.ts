import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { PGlite } from "@electric-sql/pglite";
import { drizzle } from "drizzle-orm/pglite";
import { migrate } from "drizzle-orm/pglite/migrator";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { WebSocketServer } from "ws";
import * as schema from "@/lib/db/schema";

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

/** Home Assistant as the add-on reaches it through the Supervisor: REST and WebSocket under `/core`, with the Supervisor's token. */
const states = [
  { entity_id: "light.hue_lamp_2", state: "on", attributes: { friendly_name: "Hue lamp 2", supported_color_modes: ["onoff"] } },
  { entity_id: "switch.kitchen_plug", state: "off", attributes: { friendly_name: "Kitchen plug" } },
];
const areas: Record<string, string> = { "light.hue_lamp_2": "Den", "switch.kitchen_plug": "Kitchen" };
let logbook: { when: number; entity_id: string; name: string; state: string }[] = [];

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
    answer(message.type.endsWith("/list") ? [] : null);
  });
});

const connection = "supervisor-home";
const lamp = `${connection}:light.hue_lamp_2`;
/** How the Hearth app links an Apple Home accessory, which Home Assistant also has through its HomeKit integration. */
const applePlug = "homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:1A2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Kitchen%20plug&room=Kitchen&home=Home";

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
});
