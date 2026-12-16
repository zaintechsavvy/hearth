import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/db", () => ({ db: {} }));
vi.mock("@/lib/live/bus", () => ({ publish: vi.fn(), userTopic: String }));

const { inviteDecision, openSignUp, signUpDecision } = await import("./invites");

const now = new Date("2026-12-16T12:00:00Z");
const later = new Date("2026-12-20T12:00:00Z");
const earlier = new Date("2026-12-10T12:00:00Z");
const row = { ownerId: "owner", role: "member" as const, expiresAt: later, usedBy: null };
const stranger = { id: "me", ownerId: null, role: null, hosting: false };

describe("inviteDecision", () => {
  it("joins with an unused invite that has not expired", () => {
    expect(inviteDecision(row, stranger, now)).toEqual({ kind: "join" });
  });

  it("says why an invite cannot be used", () => {
    expect(inviteDecision(undefined, stranger, now)).toEqual({ kind: "refuse", problem: "invalid" });
    expect(inviteDecision({ ...row, expiresAt: earlier }, stranger, now)).toEqual({ kind: "refuse", problem: "expired" });
    expect(inviteDecision({ ...row, usedBy: "someone" }, stranger, now)).toEqual({ kind: "refuse", problem: "used" });
    expect(inviteDecision(row, { ...stranger, id: "owner" }, now)).toEqual({ kind: "refuse", problem: "own" });
    expect(inviteDecision(row, { ...stranger, hosting: true }, now)).toEqual({ kind: "refuse", problem: "shared" });
  });

  it("succeeds without change when accepted again or already in that home", () => {
    const member = { ...stranger, ownerId: "owner", role: "member" as const };
    expect(inviteDecision({ ...row, usedBy: "me" }, member, now)).toEqual({ kind: "already" });
    expect(inviteDecision({ ...row, expiresAt: earlier }, member, now)).toEqual({ kind: "already" });
    expect(inviteDecision(row, member, now)).toEqual({ kind: "already" });
  });

  it("lets a guest take up a member invite to the same home", () => {
    expect(inviteDecision(row, { ...stranger, ownerId: "owner", role: "guest" }, now)).toEqual({ kind: "join" });
  });
});

describe("signUpDecision", () => {
  it("lets the first account in with no invite", () => {
    expect(signUpDecision({ hasUsers: false, open: false, code: null, row: undefined, now })).toEqual({ ok: true });
  });

  it("refuses later accounts without a working invite", () => {
    expect(signUpDecision({ hasUsers: true, open: false, code: null, row: undefined, now })).toEqual({ ok: false, problem: "closed" });
    expect(signUpDecision({ hasUsers: true, open: false, code: "abc", row: undefined, now })).toEqual({ ok: false, problem: "invalid" });
    expect(signUpDecision({ hasUsers: true, open: false, code: "abc", row: { ...row, expiresAt: earlier }, now })).toEqual({ ok: false, problem: "expired" });
    expect(signUpDecision({ hasUsers: true, open: false, code: "abc", row: { ...row, usedBy: "x" }, now })).toEqual({ ok: false, problem: "used" });
  });

  it("lets later accounts in with a working invite, or when sign up is left open", () => {
    expect(signUpDecision({ hasUsers: true, open: false, code: "abc", row, now })).toEqual({ ok: true });
    expect(signUpDecision({ hasUsers: true, open: true, code: null, row: undefined, now })).toEqual({ ok: true });
    expect(openSignUp(false, { HEARTH_OPEN_SIGNUP: "true" })).toBe(true);
    expect(openSignUp(false, {})).toBe(false);
    expect(openSignUp(true, {})).toBe(true);
    expect(openSignUp(true, { HEARTH_OPEN_SIGNUP: "false" })).toBe(false);
  });
});
