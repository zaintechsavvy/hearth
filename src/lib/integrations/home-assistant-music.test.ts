import { afterEach, describe, expect, it, vi } from "vitest";
import { HomeAssistantProvider } from "./home-assistant";

/** A Sonos speaker that can queue, a Google speaker that cannot, and a Music Assistant player, as Home Assistant reports them. */
const FEATURES: Record<string, number> = { "media_player.kitchen": 512 | 2_097_152, "media_player.den": 512, "media_player.office_ma": 512 | 2_097_152 };

function fakeHomeAssistant(responses: Record<string, unknown> = {}) {
  const calls: { service: string; data: Record<string, unknown> }[] = [];
  vi.stubGlobal("fetch", async (input: URL, init?: RequestInit) => {
    const { pathname } = new URL(input);
    const body = init?.body ? JSON.parse(String(init.body)) : null;
    if (pathname === "/api/template") return new Response(body.template.includes("media_player.office_ma") ? "01JMASSENTRY" : "");
    if (pathname.startsWith("/api/states/")) {
      const entity = pathname.slice("/api/states/".length);
      return Response.json({ entity_id: entity, state: "idle", attributes: { supported_features: FEATURES[entity] ?? 0 } });
    }
    if (pathname.startsWith("/api/services/")) {
      const service = pathname.slice("/api/services/".length);
      calls.push({ service, data: body });
      return Response.json(service in responses ? { changed_states: [], service_response: responses[service] } : []);
    }
    return new Response(null, { status: 404 });
  });
  return calls;
}

let server = 0;
const provider = () => new HomeAssistantProvider("ha", { url: `http://ha-music-${++server}.test:8123`, token: "token" });

afterEach(() => { vi.unstubAllGlobals(); });

describe("playing addresses on a speaker", () => {
  it("plays the first and queues the rest on a speaker that can queue", async () => {
    const calls = fakeHomeAssistant();
    expect(await provider().playUrls("media_player.kitchen", ["http://h/1", "http://h/2", "http://h/3"])).toBe(3);
    expect(calls).toEqual([
      { service: "media_player/play_media", data: { entity_id: "media_player.kitchen", media_content_id: "http://h/1", media_content_type: "music" } },
      { service: "media_player/play_media", data: { entity_id: "media_player.kitchen", media_content_id: "http://h/2", media_content_type: "music", enqueue: "add" } },
      { service: "media_player/play_media", data: { entity_id: "media_player.kitchen", media_content_id: "http://h/3", media_content_type: "music", enqueue: "add" } },
    ]);
  });

  it("plays only the first on a speaker that cannot queue, which would otherwise play each over the last", async () => {
    const calls = fakeHomeAssistant();
    expect(await provider().playUrls("media_player.den", ["http://h/1", "http://h/2"])).toBe(1);
    expect(calls.map(call => call.data.media_content_id)).toEqual(["http://h/1"]);
  });
});

describe("Music Assistant", () => {
  it("reads its library through the server behind the player", async () => {
    const calls = fakeHomeAssistant({ "music_assistant/get_library": { items: [{ media_type: "playlist", uri: "library://playlist/4", name: "Rainy day" }] } });
    expect((await provider().assistantLibrary("media_player.office_ma", "playlist")).map(item => item.media)).toEqual([{ id: "library://playlist/4", type: "playlist" }]);
    expect(calls).toEqual([{ service: "music_assistant/get_library", data: { config_entry_id: "01JMASSENTRY", media_type: "playlist", limit: 200, order_by: "name" } }]);
  });

  it("says so when Home Assistant names no Music Assistant server for the player", async () => {
    fakeHomeAssistant();
    await expect(provider().assistantSearch("media_player.den", "radiohead")).rejects.toThrow(/Music Assistant/);
  });
});
