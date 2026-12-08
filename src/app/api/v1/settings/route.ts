import { NextResponse } from "next/server";
import { getHome } from "@/lib/session";
import { settingsData } from "@/lib/settings-data";

/** What the settings page shows, for the native app. Guests have no settings. */
export async function GET(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (home.role === "guest") return NextResponse.json({ error: "Guests cannot see this." }, { status: 403 });
  const forwarded = request.headers.get("x-forwarded-host");
  const opened = forwarded ? `${request.headers.get("x-forwarded-proto") ?? "https"}://${forwarded}` : new URL(request.url).origin;
  return NextResponse.json(await settingsData(home, opened));
}
