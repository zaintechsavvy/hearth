import { randomBytes } from "node:crypto";
import { NextResponse } from "next/server";
import { seal, unseal } from "@/lib/crypto";
import { requestOrigin } from "@/lib/lan-origin";
import { NATIVE_RETURN, SIGN_IN_COOKIE, authorizeUrl, pkcePair, redirectUri } from "@/lib/spotify/auth";
import { clientIdOf, spotifyLinkOf } from "@/lib/spotify/client";
import { getHome } from "@/lib/session";

/** The home a native app's sealed ticket from `/api/v1/spotify` stands for, while it lasts. */
function ticketHome(ticket: string | null) {
  try {
    const value = ticket ? unseal<{ homeId: string; expires: number }>(ticket) : null;
    return value && value.expires > Date.now() ? value.homeId : null;
  } catch {
    return null;
  }
}

/**
 * Starts signing in to Spotify with PKCE: the verifier waits in a sealed cookie for Spotify to send the person back.
 * The native app's browser has no session, so it comes with a ticket instead, and the answer goes back to the app.
 */
export async function GET(request: Request) {
  const native = ticketHome(new URL(request.url).searchParams.get("ticket"));
  const home = native ? null : await getHome();
  const homeId = native ?? home?.homeId;
  if (!homeId) return NextResponse.redirect(new URL("/sign-in", request.url));
  if (home && home.role !== "owner") return new Response(null, { status: 403 });
  const clientId = clientIdOf(await spotifyLinkOf(homeId));
  if (!clientId) return NextResponse.redirect(native ? `${NATIVE_RETURN}?spotify=client` : new URL("/settings?spotify=client#spotify", request.url));
  const { verifier, challenge } = pkcePair();
  const state = randomBytes(16).toString("base64url");
  const redirect = redirectUri(requestOrigin(request));
  const response = NextResponse.redirect(authorizeUrl({ clientId, redirectUri: redirect, challenge, state }));
  response.cookies.set(SIGN_IN_COOKIE, seal({ state, verifier, homeId, clientId, redirect, native: Boolean(native) }), {
    httpOnly: true, sameSite: "lax", secure: redirect.startsWith("https:"), path: "/api/spotify", maxAge: 600,
  });
  return response;
}
