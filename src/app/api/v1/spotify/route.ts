import { and, eq } from "drizzle-orm";
import { db } from "@/lib/db";
import { widgetItem } from "@/lib/db/schema";
import { getHome } from "@/lib/session";
import { spotifyLinkOf } from "@/lib/spotify/client";

/** Whether the home's Spotify is connected for this person, as guests cannot use it, and the speakers starred to keep music to, for the native app. */
export async function GET() {
  const home = await getHome();
  if (!home) return Response.json({ error: "Sign in to continue." }, { status: 401 });
  const [link, speakers] = await Promise.all([
    spotifyLinkOf(home.homeId),
    db.select({ data: widgetItem.data }).from(widgetItem).where(and(eq(widgetItem.userId, home.homeId), eq(widgetItem.kind, "speaker"))).orderBy(widgetItem.position),
  ]);
  return Response.json({ linked: home.role !== "guest" && Boolean(link?.refreshToken), favourites: speakers.map(row => String(row.data.name)) }, { headers: { "Cache-Control": "private, no-store" } });
}
