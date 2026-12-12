import { deviceProvider, readableError } from "@/lib/home";
import { browseAssistant } from "@/lib/music/assistant-library";
import { getHome } from "@/lib/session";

/** Music Assistant's library, read through one of its players: its folders and playlists, or what is inside one. */
export async function GET(request: Request, { params }: RouteContext<"/api/music/assistant/[device]/browse">) {
  const home = await getHome();
  if (!home) return new Response(null, { status: 401 });
  if (home.role === "guest") return new Response(null, { status: 403 });
  const search = new URL(request.url).searchParams;
  const id = search.get("id") ?? "", type = search.get("type") ?? "";
  if (!id !== !type || id.length > 500 || type.length > 60) return new Response(null, { status: 400 });
  const target = await deviceProvider(home.homeId, decodeURIComponent((await params).device));
  if (!target) return new Response(null, { status: 404 });
  try {
    return Response.json(await browseAssistant(target.provider, target.nativeId, id ? { id, type } : null), { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return Response.json({ error: readableError(error) }, { status: 502 });
  }
}
