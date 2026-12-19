import { createHash, randomBytes } from "node:crypto";
import { lanOrigin } from "@/lib/lan-origin";

/** Reading playlists, the library, and what played lately, and seeing and moving what plays. */
export const SPOTIFY_SCOPES = ["playlist-read-private", "playlist-read-collaborative", "user-library-read", "user-follow-read", "user-read-recently-played", "user-read-playback-state", "user-read-currently-playing", "user-modify-playback-state"];

/** How long a sign in the native app started can take before it has to start again. */
export const APP_SIGN_IN_MS = 10 * 60_000;

/**
 * Where Spotify sends the native app back to, caught by its browser sheet. Spotify asks for a scheme no other part of
 * the app handles, so it is not `hearth://`. It has to be registered in the Spotify app exactly as it is.
 */
export const APP_REDIRECT_URI = "hearth-spotify://callback";

/** Holds the PKCE verifier between sending someone to Spotify and Spotify sending them back. */
export const SIGN_IN_COOKIE = "hearth_spotify_sign_in";

export function pkcePair() {
  const verifier = randomBytes(48).toString("base64url");
  return { verifier, challenge: createHash("sha256").update(verifier).digest("base64url") };
}

export function authorizeUrl({ clientId, redirectUri, challenge, state }: { clientId: string; redirectUri: string; challenge: string; state: string }) {
  const params = new URLSearchParams({ response_type: "code", client_id: clientId, scope: SPOTIFY_SCOPES.join(" "), redirect_uri: redirectUri, code_challenge_method: "S256", code_challenge: challenge, state });
  return `https://accounts.spotify.com/authorize?${params}`;
}

/** Where Hearth lives: the address it was opened at when that is a trusted home network one, then BETTER_AUTH_URL, then Vercel's production address, then the address it was opened at. */
export function appOrigin(opened: string, env: Record<string, string | undefined> = process.env) {
  const base = lanOrigin(opened, env) || env.BETTER_AUTH_URL || (env.VERCEL_PROJECT_PRODUCTION_URL ? `https://${env.VERCEL_PROJECT_PRODUCTION_URL}` : opened);
  return new URL(base).origin;
}

/** The address Spotify sends people back to, which has to be registered in the Spotify app exactly as it is. */
export const redirectUri = (opened: string, env?: Record<string, string | undefined>) => `${appOrigin(opened, env)}/api/spotify/callback`;

/** Whether Spotify sends people back to `origin`: only https and loopback IPs, never plain http on a home network. */
export function acceptsRedirect(origin: string) {
  const { protocol, hostname } = new URL(origin);
  return protocol === "https:" || protocol === "http:" && (hostname === "127.0.0.1" || hostname === "[::1]");
}

/** Where a sign in from the web comes back to: Hearth's own address when Spotify accepts it, else an https away address, else nowhere, so it has to start in the app. */
export function webRedirectUri(opened: string, away: string | null, env?: Record<string, string | undefined>) {
  if (acceptsRedirect(appOrigin(opened, env))) return redirectUri(opened, env);
  return away?.startsWith("https://") ? `${new URL(away).origin}/api/spotify/callback` : null;
}
