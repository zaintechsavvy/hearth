import "server-only";
import { eq } from "drizzle-orm";
import { seal } from "@/lib/crypto";
import { db } from "@/lib/db";
import { integration, serverSetting } from "@/lib/db/schema";
import { adoptKeptTiles } from "./kept-tiles";
import { SUPERVISOR_NAME, SUPERVISOR_URL, needsSupervisorConnection, supervisorConnectionId } from "./supervisor";
import type { IntegrationConfig } from "./types";

/** Connects the Home Assistant the add-on runs inside to a home with none, once per home, so removing it keeps it removed. */
export async function connectSupervisor(homeId: string) {
  if (!needsSupervisorConnection([])) return;
  const rows = await db.select({ kind: integration.kind }).from(integration).where(eq(integration.userId, homeId));
  if (!needsSupervisorConnection(rows.map(row => row.kind))) return;
  const offered = await db.insert(serverSetting).values({ key: `supervisor_offered:${homeId}`, value: true }).onConflictDoNothing().returning({ key: serverSetting.key });
  if (!offered.length) return;
  const config: IntegrationConfig = { kind: "home-assistant", url: SUPERVISOR_URL, supervisor: true };
  const id = supervisorConnectionId(homeId);
  const added = await db.insert(integration).values({ id, userId: homeId, kind: config.kind, name: SUPERVISOR_NAME, config: seal(config) }).onConflictDoNothing().returning({ id: integration.id });
  if (added.length) await adoptKeptTiles(homeId, id, config.kind);
}
