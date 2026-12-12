import { readableError } from "@/lib/home";
import { jellyfinOf } from "@/lib/jellyfin/library";
import { getHome } from "@/lib/session";

/** Relays a cover from Jellyfin with its token. The address carries the image's tag, so a cover can be cached. */
export async function GET(request: Request, { params }: RouteContext<"/api/music/jellyfin/[integration]/image/[item]">) {
  const home = await getHome();
  if (!home) return new Response(null, { status: 401 });
  if (home.role === "guest") return new Response(null, { status: 403 });
  const { integration, item } = await params;
  const tag = new URL(request.url).searchParams.get("tag") ?? "";
  if (!/^[\w-]{1,64}$/.test(item) || !/^[\w-]{1,100}$/.test(tag)) return new Response(null, { status: 400 });
  const jellyfin = await jellyfinOf(home.homeId, integration);
  if (!jellyfin) return new Response(null, { status: 404 });
  try {
    const upstream = await jellyfin.image(item, tag, request.signal);
    if (!upstream.ok || !upstream.body) return new Response(null, { status: upstream.status === 404 ? 404 : 502 });
    return new Response(upstream.body, { headers: { "Content-Type": upstream.headers.get("content-type") ?? "image/jpeg", "Cache-Control": "private, max-age=604800" } });
  } catch (error) {
    return Response.json({ error: readableError(error) }, { status: 502 });
  }
}
