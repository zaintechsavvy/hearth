import { deviceProvider, readableError } from "@/lib/home";
import { searchAssistant } from "@/lib/music/assistant-library";
import { isSearchType } from "@/lib/spotify/items";
import { getHome } from "@/lib/session";

/** Music Assistant's search, through one of its players: every kind of result, or with `type`, one kind. */
export async function GET(request: Request, { params }: RouteContext<"/api/music/assistant/[device]/search">) {
  const home = await getHome();
  if (!home) return new Response(null, { status: 401 });
  if (home.role === "guest") return new Response(null, { status: 403 });
  const search = new URL(request.url).searchParams;
  const query = search.get("q")?.trim().slice(0, 200), type = search.get("type");
  if (type !== null && !isSearchType(type)) return new Response(null, { status: 400 });
  if (!query) return Response.json({ top: null, sections: {}, next: {} });
  const target = await deviceProvider(home.homeId, decodeURIComponent((await params).device));
  if (!target) return new Response(null, { status: 404 });
  try {
    return Response.json(await searchAssistant(target.provider, target.nativeId, query, type), { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return Response.json({ error: readableError(error) }, { status: 502 });
  }
}
