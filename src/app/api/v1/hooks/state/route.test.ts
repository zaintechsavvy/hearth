import { beforeEach, describe, expect, it, vi } from "vitest";
import type { Device } from "@/lib/devices/types";

process.env.BETTER_AUTH_SECRET = "test-secret-that-is-long-enough-for-tests";

const devices: Device[] = [
  { integrationId: "ha", id: "ha:cover.garage", name: "Garage door", room: null, available: true, kind: "cover", coverClass: "garage", state: "closed", position: null, canStop: true, canSetPosition: false },
  { integrationId: "ha2", id: "ha2:cover.garage", name: "Shed door", room: null, available: true, kind: "cover", coverClass: "garage", state: "open", position: null, canStop: true, canSetPosition: false },
  { integrationId: "ha", id: "ha:lock.front", name: "Front door", room: null, available: true, kind: "lock", state: "locked" },
];

const lookAtHome = vi.fn(async (homeId: string) => ({ homeId, devices }));
const syncLiveActivities = vi.fn(async () => 1);
let running = false;
const nudge = vi.fn();

vi.mock("@/lib/monitor/sweep", () => ({ lookAtHome }));
vi.mock("@/lib/live-activities", () => ({ syncLiveActivities }));
vi.mock("@/lib/monitor/monitor", () => ({ monitorRunning: () => running, nudge, latestDevices: () => new Map(devices.map(device => [device.id, device])) }));

const { POST } = await import("./route");
const { webhookToken } = await import("@/lib/crypto");

const call = (body: unknown, token: string | null = webhookToken("home-1")) => POST(new Request("http://hearth.test/api/v1/hooks/state", {
  method: "POST",
  headers: { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) },
  body: JSON.stringify(body),
}));

beforeEach(() => {
  running = false;
  vi.clearAllMocks();
});

describe("POST /api/v1/hooks/state", () => {
  it("refuses a missing or forged token", async () => {
    expect((await call({ entity_id: "cover.garage" }, null)).status).toBe(401);
    expect((await call({ entity_id: "cover.garage" }, `home-2.${webhookToken("home-1").split(".")[1]}`)).status).toBe(401);
    expect(lookAtHome).not.toHaveBeenCalled();
  });

  it("refuses a body without an entity id", async () => {
    expect((await call({ state: "open" })).status).toBe(400);
  });

  it("looks at the token's home and pushes to the activities of every device that follows the entity", async () => {
    const response = await call({ entity_id: "cover.garage", state: "closed" });
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ entity_id: "cover.garage", state: "closed", devices: ["ha:cover.garage", "ha2:cover.garage"] });
    expect(lookAtHome).toHaveBeenCalledWith("home-1");
    expect(syncLiveActivities).toHaveBeenCalledWith("home-1", [devices[0], devices[1]]);
  });

  it("only nudges a running monitor, which pushes on its own", async () => {
    running = true;
    const response = await call({ entity_id: "lock.front", state: "unlocked" });
    expect(response.status).toBe(202);
    expect(await response.json()).toMatchObject({ devices: ["ha:lock.front"] });
    expect(nudge).toHaveBeenCalledWith("home-1");
    expect(lookAtHome).not.toHaveBeenCalled();
  });
});
