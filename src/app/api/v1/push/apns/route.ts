import { and, eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { apnsRegistration } from "@/lib/apns-registration";
import { db } from "@/lib/db";
import { apnsDevice } from "@/lib/db/schema";
import { serverPush } from "@/lib/live-activities";
import { getHome, getUser } from "@/lib/session";

/**
 * Registers the native app's APNs token for the signed-in person: `{ token, environment, bundleId, label? }`. Answers
 * what the server pushes itself, so the app leaves those alerts to it instead of posting its own too.
 */
export async function POST(request: Request) {
  const home = await getHome();
  if (!home) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  const { user } = home;
  const parsed = apnsRegistration.safeParse(await request.json().catch(() => null));
  if (!parsed.success) return NextResponse.json({ error: "That device token is not valid." }, { status: 400 });
  const { token, environment, bundleId, label } = parsed.data;
  await db.insert(apnsDevice).values({ token, userId: user.id, environment, bundleId, label })
    .onConflictDoUpdate({ target: apnsDevice.token, set: { userId: user.id, environment, bundleId, label } });
  return NextResponse.json(home.role === "guest" ? { push: false, leftOpen: false } : await serverPush(home.homeId));
}

/** Forgets a token, as the app does when it signs out: `{ token }`. */
export async function DELETE(request: Request) {
  const user = await getUser();
  const token = String(((await request.json().catch(() => null)) as { token?: unknown } | null)?.token ?? "").toLowerCase();
  if (user && token) await db.delete(apnsDevice).where(and(eq(apnsDevice.token, token), eq(apnsDevice.userId, user.id)));
  return new Response(null, { status: 204 });
}
