import { readableError } from "@/lib/home";
import { jellyfinById } from "@/lib/jellyfin/library";
import { validStream } from "@/lib/jellyfin/stream";

const PASSED = ["content-type", "content-length", "content-range", "accept-ranges"];

/**
 * A song for a speaker, which holds a signed link from `streamUrl` instead of a session. Ranges pass through, so a
 * speaker can seek and resume.
 */
async function relay(request: Request, { params }: RouteContext<"/api/music/jellyfin/[integration]/stream/[item]">) {
  const { integration, item } = await params;
  if (!/^[\w-]{1,64}$/.test(item) || !validStream(integration, item, new URL(request.url).searchParams)) return new Response(null, { status: 403 });
  const jellyfin = await jellyfinById(integration);
  if (!jellyfin) return new Response(null, { status: 404 });
  try {
    const upstream = await jellyfin.stream(item, { signal: request.signal, method: request.method, range: request.headers.get("range") });
    if (!upstream.ok) return new Response(null, { status: upstream.status === 404 ? 404 : 502 });
    const headers = new Headers({ "Cache-Control": "no-store" });
    for (const name of PASSED) {
      const value = upstream.headers.get(name);
      if (value) headers.set(name, value);
    }
    return new Response(request.method === "HEAD" ? null : upstream.body, { status: upstream.status, headers });
  } catch (error) {
    return Response.json({ error: readableError(error) }, { status: 502 });
  }
}

export { relay as GET, relay as HEAD };
