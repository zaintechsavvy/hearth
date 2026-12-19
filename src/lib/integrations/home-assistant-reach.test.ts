import { afterEach, describe, expect, it, vi } from "vitest";
import { HomeAssistantProvider } from "./home-assistant";
import { IntegrationError } from "./types";

/**
 * A HomeKit fan, as Home Assistant reports it, recording each service called. It answers a forced poll when `wakes`,
 * after `reads` more state reads when its answer lands late, or when a command reaches it with `wakesOnCommand`.
 */
function fakeHomeAssistant(state: string, wakes: boolean, { reads = 0, wakesOnCommand = false } = {}) {
  const calls: string[] = [];
  let current = state;
  let late = -1;
  vi.stubGlobal("fetch", async (input: URL) => {
    const { pathname } = new URL(input);
    if (pathname === "/api/states/fan.standing") {
      if (late >= 0 && late-- === 0) current = "off";
      return Response.json({ entity_id: "fan.standing", state: current, attributes: { friendly_name: "Standing fan" } });
    }
    if (pathname.startsWith("/api/services/")) {
      const service = pathname.slice("/api/services/".length);
      calls.push(service);
      if (service === "homeassistant/update_entity" && wakes) {
        if (reads) late = reads;
        else current = "off";
      } else if (service !== "homeassistant/update_entity" && wakesOnCommand) current = "on";
      return Response.json([]);
    }
    return new Response(null, { status: 404 });
  });
  return calls;
}

let server = 0;
const provider = () => new HomeAssistantProvider("ha", { url: `http://ha-reach-${++server}.test:8123`, token: "token" });

afterEach(() => { vi.useRealTimers(); vi.unstubAllGlobals(); });

describe("commands to an unavailable entity", () => {
  it("sends straight away when the entity is reachable", async () => {
    const calls = fakeHomeAssistant("off", false);
    await provider().execute("fan.standing", { type: "power", on: true });
    expect(calls).toEqual(["homeassistant/turn_on"]);
  });

  it("asks Home Assistant to poll it first, then sends once it answers", async () => {
    const calls = fakeHomeAssistant("unavailable", true);
    await provider().execute("fan.standing", { type: "fanSpeed", value: 60 });
    expect(calls).toEqual(["homeassistant/update_entity", "fan/set_percentage"]);
  });

  it("waits a moment for a poll whose answer lands late, then sends", async () => {
    vi.useFakeTimers({ toFake: ["setTimeout"] });
    const calls = fakeHomeAssistant("unavailable", true, { reads: 2 });
    const sent = provider().execute("fan.standing", { type: "power", on: true });
    await vi.runAllTimersAsync();
    await expect(sent).resolves.toBeUndefined();
    expect(calls).toEqual(["homeassistant/update_entity", "homeassistant/turn_on"]);
  });

  it("still sends to an entity the poll did not reach, and succeeds if the command brings it back", async () => {
    vi.useFakeTimers({ toFake: ["setTimeout"] });
    const calls = fakeHomeAssistant("unavailable", false, { wakesOnCommand: true });
    const sent = provider().execute("fan.standing", { type: "power", on: true });
    await vi.runAllTimersAsync();
    await expect(sent).resolves.toBeUndefined();
    expect(calls).toEqual(["homeassistant/update_entity", "homeassistant/turn_on"]);
  });

  it("says it is not responding only once the command was sent and it is still unavailable", async () => {
    vi.useFakeTimers({ toFake: ["setTimeout"] });
    const calls = fakeHomeAssistant("unavailable", false);
    const sent = provider().execute("fan.standing", { type: "power", on: true });
    const failed = expect(sent).rejects.toThrow("Standing fan is not responding to Home Assistant.");
    await vi.runAllTimersAsync();
    await failed;
    await expect(sent).rejects.toBeInstanceOf(IntegrationError);
    expect(calls).toEqual(["homeassistant/update_entity", "homeassistant/turn_on"]);
  });

  it("does not poll an entity whose state is unknown", async () => {
    const calls = fakeHomeAssistant("unknown", false);
    await provider().execute("fan.standing", { type: "power", on: false });
    expect(calls).toEqual(["homeassistant/turn_off"]);
  });
});

describe("pulling to refresh", () => {
  it("has Home Assistant read its doors and locks from the devices, so a garage closed by hand shows closed", async () => {
    const polled: unknown[] = [];
    let garage = "open";
    vi.stubGlobal("fetch", async (input: URL, init?: RequestInit) => {
      const { pathname } = new URL(input);
      if (pathname === "/api/states") {
        return Response.json([
          { entity_id: "cover.garage", state: garage, attributes: { device_class: "garage", friendly_name: "Garage" } },
          { entity_id: "lock.front", state: "locked", attributes: {} },
          { entity_id: "light.hall", state: "off", attributes: {} },
        ]);
      }
      if (pathname === "/api/config") return Response.json({ unit_system: { temperature: "°C" } });
      if (pathname === "/api/services/homeassistant/update_entity") {
        polled.push(JSON.parse(String(init?.body)).entity_id);
        garage = "closed";
        return Response.json([]);
      }
      return Response.json([]);
    });
    const home = provider();
    await home.refresh();
    expect(polled).toEqual([["cover.garage", "lock.front"]]);
    const { devices } = await home.listDevices();
    expect(devices.find(device => device.id === "ha:cover.garage")).toMatchObject({ kind: "cover", state: "closed" });
  });
});
