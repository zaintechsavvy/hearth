import { beforeEach, describe, expect, it, vi } from "vitest";
import type { DashboardPage } from "@/lib/dashboard/layout";
import type { HomeAccess } from "@/lib/household";

const inserted: unknown[] = [];
const insert = vi.fn(() => ({ values: (row: unknown) => ({ onConflictDoNothing: async () => { inserted.push(row); } }) }));
let pages: DashboardPage[] = [];

vi.mock("@/lib/db", () => ({ db: { insert } }));
vi.mock("@/lib/home", () => ({ getPreferences: async () => ({ pages }) }));

const { dismissTileFor } = await import("./dismissed-tiles");

const member: HomeAccess = { user: { id: "me", name: "Me", email: "me@hearth.test" }, homeId: "home-1", role: "member", pages: null, ownerName: "Owner" };

beforeEach(() => {
  inserted.length = 0;
  pages = [{ id: "home", name: "Home", layout: [
    { id: "t1", kind: "camera", link: "homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Porch", size: "4x3" },
    { id: "t2", kind: "camera", link: "camera:abc", size: "4x3" },
    { id: "ha:light.desk", size: "2x1" },
  ] }];
});

describe("dismissTileFor", () => {
  it("hides an Apple Home camera tile for this person in this home", async () => {
    expect(await dismissTileFor(member, "t1")).toEqual({ ok: true });
    expect(inserted).toEqual([{ userId: "me", homeId: "home-1", tileId: "t1" }]);
  });

  it("refuses tiles that are not Apple Home cameras, or are gone", async () => {
    for (const tileId of ["t2", "ha:light.desk", "missing", 42, null]) expect((await dismissTileFor(member, tileId)).ok).toBe(false);
    expect(inserted).toEqual([]);
  });
});
