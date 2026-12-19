import { NextResponse } from "next/server";
import { recordAppleHome } from "@/lib/apple-home-activity";
import { readJson } from "@/lib/api-v1";
import { atLeast } from "@/lib/household";
import { getHome } from "@/lib/session";

/** A change the Hearth app saw on an Apple Home device: `{ link, name, room, kind, state, mine }`. */
export async function POST(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (!atLeast(home.role, "member")) return NextResponse.json({ error: "Guests cannot do this." }, { status: 403 });
  const result = await recordAppleHome(home, await readJson(request));
  return result.ok ? NextResponse.json(result) : NextResponse.json({ error: result.error }, { status: 400 });
}
