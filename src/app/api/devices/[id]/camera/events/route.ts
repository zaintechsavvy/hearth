import { NextResponse } from "next/server";
import { EVENT_GROUPS, type EventGroup } from "@/lib/cameras/camera-events";
import { deviceProvider, readableError } from "@/lib/home";
import { guestCanReach } from "@/lib/household";
import { getHome } from "@/lib/session";

const GROUPS = new Set<string>(EVENT_GROUPS.map(group => group.value));
const LIMIT = 50;

/** What a camera detected recently, newest first: `?labels=person,car` keeps only those groups, `?limit=` up to 50. */
export async function GET(request: Request, { params }: RouteContext<"/api/devices/[id]/camera/events">) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  const id = decodeURIComponent((await params).id);
  if (home.role === "guest" && !(await guestCanReach(home, id))) return new Response(null, { status: 403 });
  const target = await deviceProvider(home.homeId, id);
  if (!target?.provider.cameraEvents) return NextResponse.json({ error: "This camera keeps no events." }, { status: 404 });
  const search = new URL(request.url).searchParams;
  const groups = (search.get("labels") ?? "").split(",").filter((group): group is EventGroup => GROUPS.has(group));
  const limit = Math.min(Math.max(Number.parseInt(search.get("limit") ?? "", 10) || 30, 1), LIMIT);
  try {
    return NextResponse.json({ events: await target.provider.cameraEvents(target.nativeId, groups, limit) }, { headers: { "Cache-Control": "private, no-store" } });
  } catch (error) {
    return NextResponse.json({ error: readableError(error) }, { status: 502 });
  }
}
