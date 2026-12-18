import { z } from "zod";
import { deviceProvider, readableError } from "@/lib/home";
import { jellyfinOf, jellyfinTracks } from "@/lib/jellyfin/library";
import { streamUrl } from "@/lib/jellyfin/stream";
import { requestOrigin } from "@/lib/lan-origin";
import { getHome } from "@/lib/session";
import { appOrigin } from "@/lib/spotify/auth";

const playInput = z.object({
  media: z.object({ id: z.string().regex(/^[\w-]{1,64}$/), type: z.enum(["track", "album", "artist", "playlist"]) }),
  /** The speaker, as a Hearth device id. */
  device: z.string().min(1).max(300),
  shuffle: z.boolean().default(false),
});

/**
 * Plays a song, album, artist, or playlist from Jellyfin on one of the home's speakers, handing it signed links to
 * Hearth's stream route. Answers how many songs play: a speaker that cannot queue plays only the first.
 */
export async function POST(request: Request, { params }: RouteContext<"/api/music/jellyfin/[integration]/play">) {
  const home = await getHome();
  if (!home) return new Response(null, { status: 401 });
  if (home.role === "guest") return new Response(null, { status: 403 });
  const parsed = playInput.safeParse(await request.json().catch(() => null));
  if (!parsed.success) return new Response(null, { status: 400 });
  const { media, device, shuffle } = parsed.data;
  const [jellyfin, target] = await Promise.all([jellyfinOf(home.homeId, (await params).integration), deviceProvider(home.homeId, device)]);
  if (!jellyfin || !target) return new Response(null, { status: 404 });
  if (!target.provider.playUrls) return Response.json({ error: "That speaker cannot play music from Jellyfin." }, { status: 501 });
  try {
    const origin = appOrigin(requestOrigin(request));
    const tracks = await jellyfinTracks(jellyfin, media, shuffle);
    const playing = await target.provider.playUrls(target.nativeId, tracks.map(track => streamUrl(origin, jellyfin.integrationId, track)));
    return Response.json({ playing, total: tracks.length });
  } catch (error) {
    return Response.json({ error: readableError(error) }, { status: 502 });
  }
}
