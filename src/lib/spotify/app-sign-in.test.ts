import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const store = vi.hoisted(() => ({ row: { userId: "home", clientId: "a".repeat(32) } as Record<string, unknown> | undefined, saved: [] as unknown[] }));

vi.mock("@/lib/db", () => {
  const upsert = { values: (values: unknown) => ({ onConflictDoUpdate: async () => { store.saved.push(values); } }) };
  return { db: { query: { spotifyLink: { findFirst: async () => store.row } }, insert: () => upsert } };
});
vi.mock("@/lib/crypto", () => ({
  seal: (value: unknown) => JSON.stringify(value),
  unseal: (value: string) => JSON.parse(value),
  unsealOrNull: (value: string) => { try { return JSON.parse(value); } catch { return null; } },
}));

const { finishAppSignIn, startAppSignIn } = await import("./app-sign-in");
const { APP_REDIRECT_URI } = await import("./auth");

function spotifyAccounts() {
  const tokenBodies: URLSearchParams[] = [];
  vi.stubGlobal("fetch", async (input: string | URL, init?: RequestInit) => {
    const url = String(input);
    if (url === "https://accounts.spotify.com/api/token") {
      tokenBodies.push(init?.body as URLSearchParams);
      return Response.json({ access_token: "access", refresh_token: "refresh", expires_in: 3600 });
    }
    if (url.endsWith("/v1/me")) return Response.json({ display_name: "Alex", id: "alex" });
    return new Response(null, { status: 404 });
  });
  return tokenBodies;
}

describe("signing in to Spotify from the app", () => {
  beforeEach(() => {
    store.row = { userId: "home", clientId: "a".repeat(32) };
    store.saved = [];
  });
  afterEach(() => { vi.unstubAllGlobals(); vi.useRealTimers(); });

  it("sends Spotify back to the app's own scheme with a PKCE challenge", async () => {
    const { url, ticket } = await startAppSignIn("home");
    const params = new URL(url).searchParams;
    expect(params.get("redirect_uri")).toBe(APP_REDIRECT_URI);
    expect(params.get("client_id")).toBe("a".repeat(32));
    expect(params.get("code_challenge_method")).toBe("S256");
    expect(JSON.parse(ticket)).toMatchObject({ homeId: "home", state: params.get("state"), clientId: "a".repeat(32) });
  });

  it("trades the code with the verifier and the same redirect, never a secret, and keeps the tokens", async () => {
    const bodies = spotifyAccounts();
    const { url, ticket } = await startAppSignIn("home");
    const state = new URL(url).searchParams.get("state");
    await finishAppSignIn("home", { code: "the-code", state, ticket });
    expect(Object.fromEntries(bodies[0])).toEqual({
      grant_type: "authorization_code", code: "the-code", redirect_uri: APP_REDIRECT_URI, client_id: "a".repeat(32), code_verifier: JSON.parse(ticket).verifier,
    });
    expect(store.saved).toEqual([expect.objectContaining({ userId: "home", accessToken: JSON.stringify("access"), refreshToken: JSON.stringify("refresh"), account: "Alex" })]);
  });

  it("refuses a ticket for another home, another state, an old one, or a changed Client ID", async () => {
    const bodies = spotifyAccounts();
    const { url, ticket } = await startAppSignIn("home");
    const state = new URL(url).searchParams.get("state");
    await expect(finishAppSignIn("other", { code: "c", state, ticket })).rejects.toThrow("ran out");
    await expect(finishAppSignIn("home", { code: "c", state: "forged", ticket })).rejects.toThrow("ran out");
    await expect(finishAppSignIn("home", { code: "c", state, ticket: "not sealed" })).rejects.toThrow("ran out");
    await expect(finishAppSignIn("home", { code: "", state, ticket })).rejects.toThrow("ran out");
    store.row = { userId: "home", clientId: "b".repeat(32) };
    await expect(finishAppSignIn("home", { code: "c", state, ticket })).rejects.toThrow("ran out");
    store.row = { userId: "home", clientId: "a".repeat(32) };
    vi.useFakeTimers({ now: Date.now() + 11 * 60_000 });
    await expect(finishAppSignIn("home", { code: "c", state, ticket })).rejects.toThrow("ran out");
    expect(bodies).toEqual([]);
  });

  it("needs a Client ID to start", async () => {
    store.row = undefined;
    vi.stubEnv("SPOTIFY_CLIENT_ID", "");
    await expect(startAppSignIn("home")).rejects.toThrow("Client ID");
    vi.unstubAllEnvs();
  });
});
