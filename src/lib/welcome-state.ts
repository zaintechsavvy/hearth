import "server-only";
import { eq } from "drizzle-orm";
import { db } from "@/lib/db";
import { camera, integration, preference } from "@/lib/db/schema";
import type { HomeAccess } from "@/lib/household";
import { needsWelcome } from "@/lib/welcome";

/** Where someone stands with first-run setup: whether they finished it, and what their home already has. */
export async function welcomeState(access: HomeAccess) {
  const [person, home, connections, cameras] = await Promise.all([
    db.query.preference.findFirst({ where: eq(preference.userId, access.user.id), columns: { onboardedAt: true } }),
    db.query.preference.findFirst({ where: eq(preference.userId, access.homeId), columns: { layout: true, pages: true, location: true } }),
    db.select({ id: integration.id, name: integration.name, kind: integration.kind }).from(integration).where(eq(integration.userId, access.homeId)),
    db.select({ id: camera.id }).from(camera).where(eq(camera.userId, access.homeId)),
  ]);
  const onboardedAt = person?.onboardedAt ?? null;
  const tiles = (home?.layout.length ?? 0) + (home?.pages ?? []).reduce((count, page) => count + page.layout.length, 0);
  return {
    onboardedAt,
    location: home?.location ?? null,
    connections,
    needed: needsWelcome({ role: access.role, onboardedAt, integrations: connections.length, cameras: cameras.length, tiles }),
  };
}
