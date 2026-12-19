import { NextResponse, after } from "next/server";
import { loadHome, refreshHome } from "@/lib/home";
import { guestView } from "@/lib/household";
import { recordSnapshot } from "@/lib/monitor/recorder";
import { getHome } from "@/lib/session";
import { isServerless } from "@/lib/setup-check";

/** `?fresh=1`, from a pull to refresh, has the integrations read their devices again first. */
export async function GET(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (new URL(request.url).searchParams.get("fresh") === "1") await refreshHome(home.homeId);
  const snapshot = await loadHome(home.homeId);
  if (isServerless()) after(() => recordSnapshot(home.homeId, snapshot.devices));
  return NextResponse.json(home.role === "guest" ? guestView(snapshot, home.pages ?? []) : snapshot);
}
