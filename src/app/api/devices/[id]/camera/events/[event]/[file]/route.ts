import { EVENT_FILES, type EventFile } from "@/lib/cameras/camera-events";
import { deviceProvider } from "@/lib/home";
import { guestCanReach } from "@/lib/household";
import { getHome } from "@/lib/session";

/** Not the length when the body was compressed upstream: fetch hands it over decompressed. */
const PASSED_HEADERS = ["content-type", "content-range", "accept-ranges"];

/** A detection's snapshot, thumbnail, or clip, relayed so the camera's credentials stay on the server. Clips pass `Range` through for seeking. */
export async function GET(request: Request, { params }: RouteContext<"/api/devices/[id]/camera/events/[event]/[file]">) {
  const home = await getHome();
  if (!home) return new Response(null, { status: 401 });
  const { id: rawId, event, file } = await params;
  const id = decodeURIComponent(rawId);
  if (home.role === "guest" && !(await guestCanReach(home, id))) return new Response(null, { status: 403 });
  if (!(EVENT_FILES as readonly string[]).includes(file)) return new Response(null, { status: 404 });
  const target = await deviceProvider(home.homeId, id);
  if (!target?.provider.cameraEventMedia) return new Response(null, { status: 404 });
  const height = Number.parseInt(new URL(request.url).searchParams.get("height") ?? "", 10);
  try {
    const upstream = await target.provider.cameraEventMedia(target.nativeId, decodeURIComponent(event), file as EventFile, {
      range: request.headers.get("range"),
      height: height >= 60 && height <= 2160 ? height : null,
      signal: request.signal,
    });
    if (!upstream.ok || !upstream.body) return new Response(null, { status: upstream.status === 404 ? 404 : 502 });
    const headers = new Headers({ "Cache-Control": "private, max-age=300" });
    for (const name of PASSED_HEADERS) {
      const value = upstream.headers.get(name);
      if (value) headers.set(name, value);
    }
    const length = upstream.headers.get("content-length");
    if (length && !upstream.headers.get("content-encoding")) headers.set("Content-Length", length);
    return new Response(upstream.body, { status: upstream.status, headers });
  } catch {
    return new Response(null, { status: 502 });
  }
}
