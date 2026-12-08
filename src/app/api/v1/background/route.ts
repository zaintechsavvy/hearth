import { NextResponse } from "next/server";
import { loadBackground } from "@/lib/background-sync";
import { getHome } from "@/lib/session";

/** The background this person sees, for clients that cannot read it from the page, such as the native app. */
export async function GET() {
  if (!(await getHome())) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  return NextResponse.json(await loadBackground());
}
