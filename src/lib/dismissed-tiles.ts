import "server-only";
import { and, eq } from "drizzle-orm";
import type { ActionResult } from "@/lib/action-helpers";
import { canDismiss } from "@/lib/dashboard/layout";
import { db } from "@/lib/db";
import { dismissedTile } from "@/lib/db/schema";
import { getPreferences } from "@/lib/home";
import type { HomeAccess } from "@/lib/household";

export async function dismissedTiles(access: HomeAccess) {
  const rows = await db.select({ tileId: dismissedTile.tileId }).from(dismissedTile).where(and(eq(dismissedTile.userId, access.user.id), eq(dismissedTile.homeId, access.homeId)));
  return rows.map(row => row.tileId);
}

export async function dismissTileFor(access: HomeAccess, tileId: unknown): Promise<ActionResult> {
  const { pages } = await getPreferences(access.homeId);
  if (!canDismiss(pages, tileId)) return { ok: false, error: "That tile is gone. Reload the page." };
  await db.insert(dismissedTile).values({ userId: access.user.id, homeId: access.homeId, tileId }).onConflictDoNothing();
  return { ok: true };
}
