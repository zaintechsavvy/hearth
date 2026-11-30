import { NextResponse, after } from "next/server";
import { loadHome } from "@/lib/home";
import { guestView } from "@/lib/household";
import { recordSnapshot } from "@/lib/monitor/recorder";
import { getHome } from "@/lib/session";
import { isServerless } from "@/lib/setup-check";

export async function GET() {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  const snapshot = await loadHome(home.homeId);
  if (isServerless()) after(() => recordSnapshot(home.homeId, snapshot.devices));
  return NextResponse.json(home.role === "guest" ? guestView(snapshot, home.pages ?? []) : snapshot);
}
