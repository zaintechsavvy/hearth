import { readableError } from "@/lib/home";
import { browseJellyfin, jellyfinOf } from "@/lib/jellyfin/library";
import { getHome } from "@/lib/session";

/** A Jellyfin library: its Albums and Artists folders and playlists, or what is inside one. */
export async function GET(request: Request, { params }: RouteContext<"/api/music/jellyfin/[integration]/browse">) {
  const home = await getHome();
  if (!home) return new Response(null, { status: 401 });
  if (home.role === "guest") return new Response(null, { status: 403 });
  const search = new URL(request.url).searchParams;
  const id = search.get("id") ?? "", type = search.get("type") ?? "";
  if (!id !== !type || id.length > 100 || type.length > 20) return new Response(null, { status: 400 });
  const jellyfin = await jellyfinOf(home.homeId, (await params).integration);
  if (!jellyfin) return new Response(null, { status: 404 });
  try {
    return Response.json(await browseJellyfin(jellyfin, id ? { id, type } : null), { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return Response.json({ error: readableError(error) }, { status: 502 });
  }
}
