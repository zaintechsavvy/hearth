import { NextResponse } from "next/server";
import { readJson } from "@/lib/api-v1";
import { readableError } from "@/lib/home";
import { getHome } from "@/lib/session";
import { finishAppSignIn } from "@/lib/spotify/app-sign-in";

/** Finishes the native app's sign in: `{ code, state, ticket }`, the code and state from Spotify and the ticket from `POST /api/v1/spotify`. */
export async function POST(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (home.role !== "owner") return NextResponse.json({ error: "Only the owner can connect Spotify." }, { status: 403 });
  const body = await readJson(request);
  try {
    await finishAppSignIn(home.homeId, { code: body?.code, state: body?.state, ticket: body?.ticket });
    return NextResponse.json({ ok: true });
  } catch (error) {
    return NextResponse.json({ error: readableError(error) }, { status: 400 });
  }
}
