import { beforeEach, describe, expect, it, vi } from "vitest";
import type { HomeAccess } from "@/lib/household";
import { HlsUnsupportedError, IntegrationError } from "@/lib/integrations/types";

const member: HomeAccess = { user: { id: "me", name: "Me", email: "me@hearth.test" }, homeId: "home-1", role: "member", pages: null, ownerName: "Owner" };
const cameraHls = vi.fn<(nativeId: string) => Promise<string>>();

vi.mock("@/lib/db", () => ({ db: {} }));
vi.mock("@/lib/session", () => ({ getHome: async () => member }));
vi.mock("@/lib/home", async importOriginal => ({
  ...await importOriginal<typeof import("@/lib/home")>(),
  deviceProvider: async () => ({ provider: { cameraHls }, nativeId: "camera.porch" }),
}));

const { POST } = await import("./route");

const start = () => POST(new Request("http://hearth.test/api/devices/ha%3Acamera.porch/camera/hls", { method: "POST" }), { params: Promise.resolve({ id: "ha%3Acamera.porch" }) });

beforeEach(() => { cameraHls.mockReset(); });

describe("POST /api/devices/[id]/camera/hls", () => {
  it("returns the playlist under Hearth's relay", async () => {
    cameraHls.mockResolvedValue("/api/hls/abc/master_playlist.m3u8");
    const response = await start();
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ playlist: "/api/devices/ha%3Acamera.porch/camera/hls/abc/master_playlist.m3u8" });
  });

  it("answers 409 for a camera without HLS, so the app plays MJPEG instead of retrying", async () => {
    cameraHls.mockRejectedValue(new HlsUnsupportedError("Home Assistant does not offer live HLS for this camera."));
    const response = await start();
    expect(response.status).toBe(409);
    expect(await response.json()).toEqual({ error: "Home Assistant does not offer live HLS for this camera." });
  });

  it("answers 502 for a stream that failed to start", async () => {
    cameraHls.mockRejectedValue(new IntegrationError("Home Assistant could not start a stream: Stream never started"));
    expect((await start()).status).toBe(502);
  });
});
