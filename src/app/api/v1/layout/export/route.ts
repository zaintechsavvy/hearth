import { NextResponse } from "next/server";
import { loadBackground } from "@/lib/background-sync";
import { buildExport } from "@/lib/dashboard/backup";
import { getPreferences } from "@/lib/home";
import { atLeast } from "@/lib/household";
import { getHome } from "@/lib/session";

/** Downloads the home's pages, their tiles, and this person's background as a layout export. */
export async function GET() {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (!atLeast(home.role, "member")) return NextResponse.json({ error: "Guests cannot export the dashboard." }, { status: 403 });
  const [{ pages }, background] = await Promise.all([getPreferences(home.homeId), loadBackground()]);
  const now = new Date();
  return NextResponse.json(buildExport(pages, background, now), {
    headers: { "Content-Disposition": `attachment; filename="hearth-layout-${now.toISOString().slice(0, 10)}.json"`, "Cache-Control": "no-store" },
  });
}
