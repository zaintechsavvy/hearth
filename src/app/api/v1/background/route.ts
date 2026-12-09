import { NextResponse } from "next/server";
import { readJson, runAction } from "@/lib/api-v1";
import { loadBackground, saveBackground, setShareBackground } from "@/lib/background-sync";
import { getHome } from "@/lib/session";

/** The background this person sees, for clients that cannot read it from the page, such as the native app. */
export async function GET() {
  if (!(await getHome())) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  return NextResponse.json(await loadBackground());
}

/** Saves this person's background for every screen they sign in on. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => saveBackground(body));
}

/** Shares the owner's background with the household: `{ share }`. */
export async function PATCH(request: Request) {
  const body = await readJson(request);
  return runAction(() => setShareBackground(body?.share === true));
}
