import { NextResponse } from "next/server";
import { readJson } from "@/lib/api-v1";
import { makeTicket, signInInput } from "@/lib/integrations/home-assistant-sign-in";
import { requestOrigin } from "@/lib/lan-origin";
import { getHome } from "@/lib/session";
import { appOrigin } from "@/lib/spotify/auth";

/**
 * Where the native app starts signing in to Home Assistant: `{ url, name? }`. Its browser has no session, so the address
 * carries a sealed ticket for this home that lasts a couple of minutes, and the answer comes back to `hearth://ha-connected`.
 */
export async function POST(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (home.role !== "owner") return NextResponse.json({ error: `Only ${home.ownerName} can connect Home Assistant.` }, { status: 403 });
  const parsed = signInInput.safeParse(await readJson(request));
  if (!parsed.success) return NextResponse.json({ error: parsed.error.issues[0]?.message ?? "Enter Home Assistant's address." }, { status: 400 });
  const query = new URLSearchParams({ ticket: makeTicket(home.homeId, parsed.data), app: "1" });
  return NextResponse.json({ url: `${appOrigin(requestOrigin(request))}/api/integrations/home-assistant/start?${query}` });
}
