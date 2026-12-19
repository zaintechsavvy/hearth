import { beforeEach, describe, expect, it, vi } from "vitest";
import { HomeAssistantCommandError } from "./home-assistant-live";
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
