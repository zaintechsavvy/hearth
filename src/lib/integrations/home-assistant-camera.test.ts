import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { HomeAssistantCommandError } from "./home-assistant-live";
import { SUPERVISOR_URL } from "./supervisor";
import { HlsUnsupportedError } from "./types";

const request = vi.fn();

vi.mock("./home-assistant-live", async importOriginal => ({
  ...await importOriginal<typeof import("./home-assistant-live")>(),
  homeAssistantLive: () => ({ request }),
}));

const { HomeAssistantProvider } = await import("./home-assistant");
const provider = new HomeAssistantProvider("ha", { url: "http://ha.test:8123", token: "token" });
const answer = (stream: () => Promise<unknown>) => request.mockImplementation(async (message: { type: string }) => {
  if (message.type === "camera/capabilities") return { result: { frontend_stream_types: ["web_rtc"] } };
  return stream();
});

beforeEach(() => { request.mockReset(); });

describe("HomeAssistantProvider.cameraHls", () => {
  it("returns the playlist Home Assistant starts", async () => {
    answer(async () => ({ result: { url: "/api/hls/abc/master_playlist.m3u8" } }));
    await expect(provider.cameraHls("camera.porch")).resolves.toBe("/api/hls/abc/master_playlist.m3u8");
  });

  it("streams a camera whose capabilities list only WebRTC, as the Frigate integration's do", async () => {
    answer(async () => ({ result: { url: "/api/hls/def/master_playlist.m3u8" } }));
    await expect(provider.cameraHls("camera.frigate_driveway")).resolves.toBe("/api/hls/def/master_playlist.m3u8");
    expect(request).toHaveBeenCalledWith({ type: "camera/stream", entity_id: "camera.frigate_driveway", format: "hls" });
  });

  it.each([
    "Camera camera.doorbell does not support streaming.",
    "camera.g3 does not support play stream service",
  ])("treats Home Assistant refusing to stream the camera as no HLS: %s", async reason => {
    answer(async () => { throw new HomeAssistantCommandError(reason, "start_stream_failed"); });
    await expect(provider.cameraHls("camera.doorbell")).rejects.toBeInstanceOf(HlsUnsupportedError);
  });

  it("keeps a stream that failed to start retryable", async () => {
    answer(async () => { throw new HomeAssistantCommandError("Stream never started", "start_stream_failed"); });
    const error = await provider.cameraHls("camera.porch").catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(Error);
    expect(error).not.toBeInstanceOf(HlsUnsupportedError);
    expect((error as Error).message).toBe("Home Assistant could not start a stream: Stream never started");
  });
});

describe("HomeAssistantProvider through the Supervisor", () => {
  const supervised = new HomeAssistantProvider("supervisor-home", { url: SUPERVISOR_URL, supervisor: true });
  const fetch = vi.fn(async () => new Response("#EXTM3U"));

  beforeEach(() => {
    fetch.mockClear();
    vi.stubGlobal("fetch", fetch);
    vi.stubEnv("SUPERVISOR_TOKEN", "supervisor-token");
  });
  afterEach(() => {
    vi.unstubAllGlobals();
    vi.unstubAllEnvs();
  });

  it("sends the Supervisor its token with every HLS playlist and segment, which its proxy refuses without", async () => {
    await supervised.cameraHlsFetch("/api/hls/abc/playlist.m3u8", "?_HLS_msn=4", AbortSignal.timeout(1000));
    expect(fetch).toHaveBeenCalledWith(new URL("http://supervisor/core/api/hls/abc/playlist.m3u8?_HLS_msn=4"), expect.objectContaining({ headers: { Authorization: "Bearer supervisor-token" } }));
  });

  it("refuses MJPEG, which the Supervisor would hold until it times out, but still relays a snapshot", async () => {
    await expect(supervised.camera("camera.porch", "stream", AbortSignal.timeout(1000))).rejects.toThrow("The Supervisor cannot relay MJPEG from Home Assistant.");
    expect(fetch).not.toHaveBeenCalled();
    await supervised.camera("camera.porch", "snapshot", AbortSignal.timeout(1000));
    expect(fetch).toHaveBeenCalledWith(new URL("http://supervisor/core/api/camera_proxy/camera.porch"), expect.objectContaining({ headers: { Authorization: "Bearer supervisor-token" } }));
  });

  it("still sends a Home Assistant reached by address its token for HLS", async () => {
    await provider.cameraHlsFetch("/api/hls/abc/master_playlist.m3u8", "", AbortSignal.timeout(1000));
    expect(fetch).toHaveBeenCalledWith(new URL("http://ha.test:8123/api/hls/abc/master_playlist.m3u8"), expect.objectContaining({ headers: { Authorization: "Bearer token" } }));
  });
});
