import { beforeEach, describe, expect, it, vi } from "vitest";
import type { HomeAccess } from "@/lib/household";

const member: HomeAccess = { user: { id: "me", name: "Me", email: "me@hearth.test" }, homeId: "home-1", role: "member", pages: null, ownerName: "Owner" };
let signedIn: HomeAccess | null = member;
const takenAt = new Date("2026-12-17T12:00:00Z");
const saveHomeKitSnapshot = vi.fn(async () => takenAt);
const readHomeKitSnapshot = vi.fn(async (): Promise<{ image: Uint8Array; takenAt: Date } | undefined> => undefined);
const publish = vi.fn();

vi.mock("@/lib/db", () => ({ db: {} }));
vi.mock("@/lib/session", () => ({ getHome: async () => signedIn }));
vi.mock("@/lib/live/bus", () => ({ publish, userTopic: (id: string) => `user:${id}` }));
vi.mock("@/lib/homekit-snapshots", async importOriginal => ({ ...await importOriginal<typeof import("@/lib/homekit-snapshots")>(), saveHomeKitSnapshot, readHomeKitSnapshot }));

const { GET, PUT } = await import("./route");

const ID = "6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C";
const jpeg = (size = 64) => { const data = new Uint8Array(size); data.set([0xff, 0xd8, 0xff, 0xe0]); return data; };
const context = (id = ID) => ({ params: Promise.resolve({ id }) });
const put = (body: BodyInit | null, headers: Record<string, string> = { "content-type": "image/jpeg" }, id = ID) =>
  PUT(new Request(`http://hearth.test/api/v1/homekit/cameras/${id}/snapshot`, { method: "PUT", headers, body }), context(id));

beforeEach(() => {
  signedIn = member;
  vi.clearAllMocks();
});

describe("PUT /api/v1/homekit/cameras/[id]/snapshot", () => {
  it("keeps a member's JPEG for the home and tells live screens", async () => {
    const response = await put(jpeg());
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ ok: true, takenAt: takenAt.toISOString() });
    expect(saveHomeKitSnapshot).toHaveBeenCalledWith("home-1", ID, jpeg());
    expect(publish).toHaveBeenCalledWith("user:home-1");
  });

  it("lets the owner upload, but not a guest or someone signed out", async () => {
    signedIn = { ...member, role: "owner" };
    expect((await put(jpeg())).status).toBe(200);
    signedIn = { ...member, role: "guest" };
    expect((await put(jpeg())).status).toBe(403);
    signedIn = null;
    expect((await put(jpeg())).status).toBe(401);
    expect(saveHomeKitSnapshot).toHaveBeenCalledTimes(1);
  });

  it("refuses other types, bodies that are not JPEG, bad ids, and pictures over 600 KB", async () => {
    expect((await put(jpeg(), { "content-type": "image/png" })).status).toBe(415);
    expect((await put(new Uint8Array([1, 2, 3]))).status).toBe(400);
    expect((await put(null)).status).toBe(400);
    expect((await put(jpeg(), undefined, "../other")).status).toBe(400);
    expect((await put(jpeg(600 * 1024 + 1))).status).toBe(413);
    expect((await put(jpeg(), { "content-type": "image/jpeg", "content-length": String(700 * 1024) })).status).toBe(413);
    expect((await put(jpeg(600 * 1024))).status).toBe(200);
    expect(saveHomeKitSnapshot).toHaveBeenCalledTimes(1);
  });
});

describe("GET /api/v1/homekit/cameras/[id]/snapshot", () => {
  const get = () => GET(new Request(`http://hearth.test/api/v1/homekit/cameras/${ID}/snapshot`), context());

  it("answers with the latest picture, cached for 30 seconds", async () => {
    readHomeKitSnapshot.mockResolvedValueOnce({ image: jpeg(), takenAt });
    const response = await get();
    expect(response.status).toBe(200);
    expect(response.headers.get("content-type")).toBe("image/jpeg");
    expect(response.headers.get("cache-control")).toBe("private, max-age=30");
    expect(new Uint8Array(await response.arrayBuffer())).toEqual(jpeg());
    expect(readHomeKitSnapshot).toHaveBeenCalledWith("home-1", ID);
  });

  it("is 404 with no picture yet, and only for members", async () => {
    expect((await get()).status).toBe(404);
    signedIn = { ...member, role: "guest" };
    expect((await get()).status).toBe(403);
    signedIn = null;
    expect((await get()).status).toBe(401);
  });
});
