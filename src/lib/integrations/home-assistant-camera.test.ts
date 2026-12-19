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
const answer = (types: string[] | undefined, stream: () => Promise<unknown>) => request.mockImplementation(async (message: { type: string }) => {
  if (message.type === "camera/capabilities") return { result: { frontend_stream_types: types } };
  return stream();
});

beforeEach(() => { request.mockReset(); });

describe("HomeAssistantProvider.cameraHls", () => {
  it("returns the playlist Home Assistant starts", async () => {
    answer(["hls", "web_rtc"], async () => ({ result: { url: "/api/hls/abc/master_playlist.m3u8" } }));
    await expect(provider.cameraHls("camera.porch")).resolves.toBe("/api/hls/abc/master_playlist.m3u8");
  });

  it("says a camera without HLS has none, so the app moves on to MJPEG", async () => {
    answer(["web_rtc"], async () => ({ result: { url: "/api/hls/abc/master_playlist.m3u8" } }));
    await expect(provider.cameraHls("camera.doorbell")).rejects.toBeInstanceOf(HlsUnsupportedError);
    expect(request).toHaveBeenCalledTimes(1);
  });

  it("treats Home Assistant refusing to stream a camera without the stream feature as no HLS", async () => {
    answer(undefined, async () => { throw new HomeAssistantCommandError("camera.g3 does not support play stream service", "home_assistant_error"); });
    request.mockImplementationOnce(async () => { throw new Error("unknown command"); });
    await expect(provider.cameraHls("camera.g3")).rejects.toBeInstanceOf(HlsUnsupportedError);
  });

  it("keeps a stream that failed to start retryable", async () => {
    answer(["hls"], async () => { throw new HomeAssistantCommandError("Stream never started", "start_stream_failed"); });
    const error = await provider.cameraHls("camera.porch").catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(Error);
    expect(error).not.toBeInstanceOf(HlsUnsupportedError);
    expect((error as Error).message).toBe("Home Assistant could not start a stream: Stream never started");
  });
});
