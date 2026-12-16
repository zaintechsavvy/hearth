import { beforeEach, describe, expect, it, vi } from "vitest";
import type { JoinResult } from "@/lib/invites";

let signedIn: { id: string } | null = { id: "me" };
let result: JoinResult = { ok: true, homeId: "owner", role: "member", joined: true };
const joinHome = vi.fn(async () => result);

vi.mock("@/lib/session", () => ({ getUser: async () => signedIn }));
vi.mock("@/lib/invites", () => ({ joinHome }));
vi.mock("next/cache", () => ({ revalidatePath: vi.fn() }));

const { POST } = await import("./route");

const call = async (body: unknown) => {
  const response = await POST(new Request("http://hearth.test/api/v1/household/invites/accept", { method: "POST", body: JSON.stringify(body) }));
  return { status: response.status, body: await response.json() };
};

beforeEach(() => {
  signedIn = { id: "me" };
  result = { ok: true, homeId: "owner", role: "member", joined: true };
  joinHome.mockClear();
});

describe("POST /api/v1/household/invites/accept", () => {
  it("joins the signed-in person with the token", async () => {
    expect(await call({ token: "abc" })).toEqual({ status: 200, body: { ok: true, homeId: "owner", role: "member", joined: true } });
    expect(joinHome).toHaveBeenCalledWith("me", "abc");
  });

  it("succeeds again for someone already in the home", async () => {
    result = { ok: true, homeId: "owner", role: "member", joined: false };
    expect(await call({ token: "abc" })).toMatchObject({ status: 200, body: { ok: true, joined: false } });
  });

  it("needs a session and a token", async () => {
    expect((await call({})).status).toBe(400);
    signedIn = null;
    expect((await call({ token: "abc" })).status).toBe(401);
    expect(joinHome).not.toHaveBeenCalled();
  });

  it("answers expired and used invites with 410 and a code", async () => {
    result = { ok: false, problem: "expired", error: "This invite has expired. Ask for a new one." };
    expect(await call({ token: "abc" })).toEqual({ status: 410, body: { error: "This invite has expired. Ask for a new one.", code: "expired" } });
    result = { ok: false, problem: "used", error: "used" };
    expect(await call({ token: "abc" })).toMatchObject({ status: 410, body: { code: "used" } });
  });
});
