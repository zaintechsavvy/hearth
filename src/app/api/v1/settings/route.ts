import { NextResponse } from "next/server";
import { requestOrigin } from "@/lib/lan-origin";
import { getHome } from "@/lib/session";
import { settingsData } from "@/lib/settings-data";

/** What the settings page shows, for the native app. Guests have no settings. */
export async function GET(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (home.role === "guest") return NextResponse.json({ error: "Guests cannot see this." }, { status: 403 });
  return NextResponse.json(await settingsData(home, requestOrigin(request)));
}
