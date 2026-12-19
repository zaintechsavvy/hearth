import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import { SPOTIFY_SCOPES, acceptsRedirect, authorizeUrl, pkcePair, redirectUri, webRedirectUri } from "./auth";

describe("Spotify sign in", () => {
  it("makes a PKCE verifier and its S256 challenge", () => {
    const { verifier, challenge } = pkcePair();
    expect(verifier).toMatch(/^[A-Za-z0-9_-]{43,128}$/);
    expect(challenge).toBe(createHash("sha256").update(verifier).digest("base64url"));
    expect(pkcePair().verifier).not.toBe(verifier);
  });

  it("asks Spotify for a code with the challenge, never a secret", () => {
    const url = new URL(authorizeUrl({ clientId: "a".repeat(32), redirectUri: "https://hearth.example.com/api/spotify/callback", challenge: "c", state: "s" }));
    expect(url.origin + url.pathname).toBe("https://accounts.spotify.com/authorize");
    expect(Object.fromEntries(url.searchParams)).toEqual({
      response_type: "code", client_id: "a".repeat(32), scope: SPOTIFY_SCOPES.join(" "), redirect_uri: "https://hearth.example.com/api/spotify/callback",
      code_challenge_method: "S256", code_challenge: "c", state: "s",
    });
  });

  it("sends Spotify back to BETTER_AUTH_URL, then Vercel's address, then where Hearth was opened", () => {
    expect(redirectUri("http://127.0.0.1:3000", { BETTER_AUTH_URL: "https://hearth.example.com/" })).toBe("https://hearth.example.com/api/spotify/callback");
    expect(redirectUri("http://127.0.0.1:3000", { VERCEL_PROJECT_PRODUCTION_URL: "hearth.vercel.app" })).toBe("https://hearth.vercel.app/api/spotify/callback");
    expect(redirectUri("http://127.0.0.1:3000", {})).toBe("http://127.0.0.1:3000/api/spotify/callback");
  });

  it("accepts only redirects Spotify does: https and loopback IPs", () => {
    expect(acceptsRedirect("https://hearth.tail1234.ts.net")).toBe(true);
    expect(acceptsRedirect("http://127.0.0.1:3000")).toBe(true);
    expect(acceptsRedirect("http://[::1]:3000")).toBe(true);
    expect(acceptsRedirect("http://localhost:3000")).toBe(false);
    expect(acceptsRedirect("http://10.0.0.83:3000")).toBe(false);
    expect(acceptsRedirect("http://hearth.tail1234.ts.net:3000")).toBe(false);
  });

  it("sends the web back to an https away address from a home network, or leaves it to the app", () => {
    const lan = { HEARTH_TRUST_LAN: "true" };
    expect(webRedirectUri("https://hearth.example.com", null, {})).toBe("https://hearth.example.com/api/spotify/callback");
    expect(webRedirectUri("http://10.0.0.83:3000", "https://home.tail1234.ts.net", lan)).toBe("https://home.tail1234.ts.net/api/spotify/callback");
    expect(webRedirectUri("http://10.0.0.83:3000", "http://100.101.102.103:3000", lan)).toBeNull();
    expect(webRedirectUri("http://10.0.0.83:3000", null, lan)).toBeNull();
  });
});
