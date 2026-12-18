import { cameraForRequest } from "@/lib/cameras/camera-access";
import { LIGHT, lightRefusal } from "@/lib/light-mode";

const PART = /^(playlist\.m3u8|init\.mp4|segment\.(ts|m4s))$/;
const PASSED_QUERY = ["id", "n"];

/**
 * An RTSP camera's HLS from the stream relay, for clients without WebRTC such as the native app. `stream.m3u8` starts a
 * session; its playlists name every other part relatively, as `hls/<part>`, so each comes back through here.
 */
export async function GET(request: Request, { params }: RouteContext<"/api/v1/cameras/[id]/hls/[...path]">) {
  if (LIGHT) return lightRefusal();
  const { id, path } = await params;
  const part = path.length === 2 && path[0] === "hls" && PART.test(path[1]) ? path[1] : null;
  if (!part && path.join("/") !== "stream.m3u8") return new Response(null, { status: 404 });
  const camera = await cameraForRequest(id);
  if (!camera) return new Response(null, { status: 404 });
  try {
    let upstream;
    if (part) {
      const query = new URL(request.url).searchParams;
      upstream = await camera.relay.hlsPart(part, new URLSearchParams(PASSED_QUERY.flatMap(key => {
        const value = query.get(key);
        return value === null ? [] : [[key, value]];
      })));
    } else {
      upstream = await camera.relay.hls(camera.stream);
      if (upstream.status === 404) {
        await camera.relay.upsert(camera.stream, camera.source);
        upstream = await camera.relay.hls(camera.stream);
      }
    }
    const headers = new Headers({ "Cache-Control": "private, no-store" });
    const type = upstream.headers.get("content-type");
    if (type) headers.set("Content-Type", type);
    return new Response(upstream.body, { status: upstream.status, headers });
  } catch {
    return new Response(null, { status: 502 });
  }
}
