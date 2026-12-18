import { NextResponse } from "next/server";
import { TEMPLATES, templateTiles } from "@/lib/dashboard/templates";
import { getHome } from "@/lib/session";

/** Each starting layout as the web template picker builds it: widgets, and a `slot:<kind>` tile for each device to pick. */
export async function GET() {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  return NextResponse.json(TEMPLATES.map(template => ({ id: template.id, name: template.name, description: template.description, tiles: templateTiles(template), usable: true })));
}
