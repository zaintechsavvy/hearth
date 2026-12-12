import { readableError } from "@/lib/home";
import { jellyfinOf, searchJellyfin } from "@/lib/jellyfin/library";
import { isSearchType } from "@/lib/spotify/items";
import { getHome } from "@/lib/session";

/** A Jellyfin library's search: every kind of result, or with `type`, one kind. */
export async function GET(request: Request, { params }: RouteContext<"/api/music/jellyfin/[integration]/search">) {
  const home = await getHome();
  if (!home) return new Response(null, { status: 401 });
  if (home.role === "guest") return new Response(null, { status: 403 });
  const search = new URL(request.url).searchParams;
  const query = search.get("q")?.trim().slice(0, 200), type = search.get("type");
  if (type !== null && !isSearchType(type)) return new Response(null, { status: 400 });
  if (!query) return Response.json({ top: null, sections: {}, next: {} });
  const jellyfin = await jellyfinOf(home.homeId, (await params).integration);
  if (!jellyfin) return new Response(null, { status: 404 });
  try {
    return Response.json(await searchJellyfin(jellyfin, query, type), { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return Response.json({ error: readableError(error) }, { status: 502 });
  }
}
