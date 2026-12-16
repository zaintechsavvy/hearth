import { and, eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { liveActivityRegistration } from "@/lib/apns-registration";
import { db } from "@/lib/db";
import { liveActivity } from "@/lib/db/schema";
import { serverPush } from "@/lib/live-activities";
import { getHome } from "@/lib/session";

/**
 * Keeps a Live Activity's latest push token so the server can update it while the app is suspended:
 * `{ activityId, token, kind, deviceId, environment, shown? }`. Answers whether the server will push to it.
 */
export async function POST(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  if (home.role === "guest") return NextResponse.json({ error: "Guests do not get Live Activities." }, { status: 403 });
  const parsed = liveActivityRegistration.safeParse(await request.json().catch(() => null));
  if (!parsed.success) return NextResponse.json({ error: "That Live Activity token is not valid." }, { status: 400 });
  const { activityId, token, kind, deviceId, environment, shown } = parsed.data;
  const row = { token, userId: home.user.id, homeId: home.homeId, kind, deviceId, environment, ...(shown ? { shown } : {}) };
  await db.insert(liveActivity).values({ activityId, ...row }).onConflictDoUpdate({ target: liveActivity.activityId, set: row });
  return NextResponse.json(await serverPush(home.homeId));
}

/** Forgets a Live Activity that ended on the phone: `{ activityId }`. */
export async function DELETE(request: Request) {
  const home = await getHome();
  const activityId = String(((await request.json().catch(() => null)) as { activityId?: unknown } | null)?.activityId ?? "");
  if (home && activityId) await db.delete(liveActivity).where(and(eq(liveActivity.activityId, activityId), eq(liveActivity.userId, home.user.id)));
  return new Response(null, { status: 204 });
}
