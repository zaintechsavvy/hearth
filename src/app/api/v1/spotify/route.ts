import { NextResponse } from "next/server";
import { readJson, runAction } from "@/lib/api-v1";
import { seal } from "@/lib/crypto";
import { getHome } from "@/lib/session";
import { NATIVE_TICKET_MS } from "@/lib/spotify/auth";
import { disconnectSpotify, saveSpotifyClientId } from "@/lib/spotify/actions";

/**
 * Where the native app starts signing in to Spotify. Its browser has no session, so the address carries a sealed
 * ticket for this home that lasts a couple of minutes, and Spotify's answer comes back to `hearth://spotify`.
 */
export async function POST(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (home.role !== "owner") return NextResponse.json({ error: "Only the owner can connect Spotify." }, { status: 403 });
  const ticket = seal({ homeId: home.homeId, expires: Date.now() + NATIVE_TICKET_MS });
  return NextResponse.json({ url: `${new URL(request.url).origin}/api/spotify/login?${new URLSearchParams({ ticket })}` });
}

/** Saves the Spotify app's Client ID: `{ clientId }`. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => saveSpotifyClientId(body?.clientId));
}

export async function DELETE() {
  return runAction(() => disconnectSpotify());
}
