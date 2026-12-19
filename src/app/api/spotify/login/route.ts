import { randomBytes } from "node:crypto";
import { NextResponse } from "next/server";
import { seal } from "@/lib/crypto";
import { requestOrigin } from "@/lib/lan-origin";
import { SIGN_IN_COOKIE, acceptsRedirect, appOrigin, authorizeUrl, pkcePair, redirectUri } from "@/lib/spotify/auth";
import { clientIdOf, spotifyLinkOf } from "@/lib/spotify/client";
import { getHome } from "@/lib/session";

/**
 * Starts signing in to Spotify from the web with PKCE: the verifier waits in a sealed cookie for Spotify to send the
 * person back. Spotify sends no one back to plain http on a home network, so from there it points to the app instead.
 */
export async function GET(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.redirect(new URL("/sign-in", request.url));
  if (home.role !== "owner") return new Response(null, { status: 403 });
  const opened = requestOrigin(request);
  const settings = (outcome: string) => NextResponse.redirect(new URL(`/settings?spotify=${outcome}#spotify`, appOrigin(opened)));
  const clientId = clientIdOf(await spotifyLinkOf(home.homeId));
  if (!clientId) return settings("client");
  if (!acceptsRedirect(appOrigin(opened))) return settings("insecure");
  const { verifier, challenge } = pkcePair();
  const state = randomBytes(16).toString("base64url");
  const redirect = redirectUri(opened);
  const response = NextResponse.redirect(authorizeUrl({ clientId, redirectUri: redirect, challenge, state }));
  response.cookies.set(SIGN_IN_COOKIE, seal({ state, verifier, homeId: home.homeId, clientId, redirect }), {
    httpOnly: true, sameSite: "lax", secure: redirect.startsWith("https:"), path: "/api/spotify", maxAge: 600,
  });
  return response;
}
