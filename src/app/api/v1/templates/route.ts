import { NextResponse } from "next/server";
import { fitsHome, TEMPLATES, templateTiles } from "@/lib/dashboard/templates";
import { loadHome } from "@/lib/home";
import { getHome } from "@/lib/session";

/** Each starting layout filled with this home's devices, as the web template picker builds them. */
export async function GET() {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  const snapshot = await loadHome(home.homeId);
  return NextResponse.json(TEMPLATES.map(template => {
    const tiles = templateTiles(template, snapshot);
    return { id: template.id, name: template.name, description: template.description, tiles, usable: fitsHome(tiles) };
  }));
}
