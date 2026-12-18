import "server-only";
import { eq } from "drizzle-orm";
import { seal } from "@/lib/crypto";
import { db } from "@/lib/db";
import { integration } from "@/lib/db/schema";
import { SUPERVISOR_NAME, SUPERVISOR_URL, needsSupervisorConnection } from "./supervisor";
import type { IntegrationConfig } from "./types";

/** Connects the Home Assistant the add-on runs inside to a home with none. One fixed id per home keeps it to one however often it runs. */
export async function connectSupervisor(homeId: string) {
  if (!needsSupervisorConnection([])) return;
  const rows = await db.select({ kind: integration.kind }).from(integration).where(eq(integration.userId, homeId));
  if (!needsSupervisorConnection(rows.map(row => row.kind))) return;
  const config: IntegrationConfig = { kind: "home-assistant", url: SUPERVISOR_URL, supervisor: true };
  await db.insert(integration).values({ id: `supervisor-${homeId}`, userId: homeId, kind: config.kind, name: SUPERVISOR_NAME, config: seal(config) }).onConflictDoNothing();
}
