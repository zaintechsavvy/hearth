"use server";

import { OK, type ActionResult } from "@/lib/action-helpers";
import { db } from "@/lib/db";
import { preference } from "@/lib/db/schema";
import { getHome } from "@/lib/session";

/** Marks first-run setup done for the person signed in, finished or skipped, so it never shows again. */
export async function finishWelcome(): Promise<ActionResult> {
  const home = await getHome();
  if (!home) return { ok: false, error: "Your session ended. Sign in again." };
  const onboardedAt = new Date();
  await db.insert(preference).values({ userId: home.user.id, onboardedAt }).onConflictDoUpdate({ target: preference.userId, set: { onboardedAt } });
  return OK;
}
