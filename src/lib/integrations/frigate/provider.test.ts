import { afterEach, describe, expect, it, vi } from "vitest";
import config from "./fixtures/config.json";
import { FrigateProvider } from "./provider";

type Handler = (url: URL, init: RequestInit) => Response;

function stub(handler: Handler) {
  const fetch = vi.fn<typeof globalThis.fetch>(async (input, init = {}) => handler(new URL(String(input)), init));
  vi.stubGlobal("fetch", fetch);
  return fetch;
}

const json = (body: unknown, status = 200) => Response.json(body, { status });
const header = (init: RequestInit, name: string) => (init.headers as Record<string, string> | undefined)?.[name];

describe("FrigateProvider", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("signs in once for the frigate_token cookie and again when it expires", async () => {
    let expired = false;
    const fetch = stub((url, init) => {
      if (url.pathname === "/api/login") return new Response(null, { headers: { "Set-Cookie": `frigate_token=${expired ? "fresh" : "old"}; Path=/; HttpOnly` } });
      if (header(init, "Cookie") === "frigate_token=old" && expired) return new Response(null, { status: 401 });
      return json(config);
    });
    const provider = new FrigateProvider("f", { url: "https://nvr.test:8971", username: "admin", password: "secret" });
    await provider.listDevices();
    await provider.listDevices();
    expired = true;
    const { devices } = await provider.listDevices();
    expect(devices.map(device => device.id)).toEqual(["f:front_door", "f:driveway", "f:garden"]);
    expect(fetch.mock.calls.filter(([url]) => String(url).endsWith("/api/login"))).toHaveLength(2);
    expect(JSON.parse(String(fetch.mock.calls[0][1]?.body))).toEqual({ user: "admin", password: "secret" });
  });

  it("sends a token as a bearer token and says when Frigate rejects it", async () => {
    stub((_url, init) => header(init, "Authorization") === "Bearer good" ? json(config) : new Response(null, { status: 401 }));
    await expect(new FrigateProvider("f", { url: "http://nvr.test:8971/", token: "good" }).check()).resolves.toBeUndefined();
    await expect(new FrigateProvider("f", { url: "http://nvr.test:8971/", token: "bad" }).check()).rejects.toThrow("Frigate rejected the token.");
  });

  it("plays go2rtc's HLS through the camera's restream, keeping only go2rtc's own query", async () => {
    const fetch = stub(() => json(config));
    const provider = new FrigateProvider("f", { url: "http://nvr.test:5000" });
    const playlist = await provider.cameraHls("driveway");
    expect(playlist).toBe("/api/hls/driveway/stream.m3u8");
    await provider.cameraHlsFetch(playlist, "", AbortSignal.timeout(1000));
    await provider.cameraHlsFetch("/api/hls/driveway/hls/segment.m4s", "?id=x1&n=4&src=other", AbortSignal.timeout(1000));
    expect(fetch.mock.calls.map(([url]) => String(url)).filter(url => url.includes("go2rtc"))).toEqual([
      "http://nvr.test:5000/api/go2rtc/stream.m3u8?src=driveway_main&mp4=flac",
      "http://nvr.test:5000/api/go2rtc/hls/segment.m4s?id=x1&n=4",
    ]);
    await expect(provider.cameraHlsFetch("/api/hls/driveway/hls/../config", "", AbortSignal.timeout(1000))).rejects.toThrow("Not a stream address.");
    await expect(provider.cameraHls("garden")).rejects.toThrow("no go2rtc restream");
  });

  it("asks for a camera's events by Frigate's labels", async () => {
    const fetch = stub(url => url.pathname === "/api/config" ? json(config) : json([]));
    await new FrigateProvider("f", { url: "http://nvr.test:5000" }).cameraEvents("front_door", ["person", "package"], 20);
    const events = new URL(String(fetch.mock.calls[1][0]));
    expect(Object.fromEntries(events.searchParams)).toEqual({ cameras: "front_door", limit: "20", include_thumbnails: "0", labels: "person,package" });
  });

  it("only relays an event's media for the camera it belongs to, passing Range on", async () => {
    const fetch = stub(url => url.pathname.endsWith("/clip.mp4") ? new Response("clip", { status: 206 }) : json({ camera: "front_door" }));
    const provider = new FrigateProvider("f", { url: "http://nvr.test:5000" });
    const clip = await provider.cameraEventMedia("front_door", "1765540800.5-abc", "clip.mp4", { range: "bytes=0-", height: null, signal: AbortSignal.timeout(1000) });
    expect(clip.status).toBe(206);
    expect(header(fetch.mock.calls[1][1] ?? {}, "Range")).toBe("bytes=0-");
    await expect(provider.cameraEventMedia("driveway", "1765540800.5-abc", "snapshot.jpg", { range: null, height: 240, signal: AbortSignal.timeout(1000) })).rejects.toThrow("another camera");
  });
});
