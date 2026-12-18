import "server-only";
import { and, eq, inArray, or, sql, type AnyColumn } from "drizzle-orm";
import { orphanIntegrationIds } from "@/lib/dashboard/layout";
import { db } from "@/lib/db";
import { automation, deviceOverride, deviceTimer, fanTimer, integration, preference, removedIntegration, scene, widgetItem } from "@/lib/db/schema";
import type { IntegrationKind } from "./types";

/**
 * Moves the tiles and device settings a removed connection left behind to a new connection of the same kind, by
 * rewriting `<old id>:` device ids to `<new id>:`. Only when exactly one removed connection of that kind still has
 * tiles, so two removed Home Assistants never end up merged into one.
 */
export async function adoptKeptTiles(homeId: string, integrationId: string, kind: IntegrationKind) {
  await db.transaction(async tx => {
    await tx.delete(removedIntegration).where(eq(removedIntegration.id, integrationId));
    const saved = await tx.query.preference.findFirst({ where: eq(preference.userId, homeId), columns: { layout: true, pages: true } });
    if (!saved) return;
    const connected = await tx.select({ id: integration.id }).from(integration).where(eq(integration.userId, homeId));
    const orphans = orphanIntegrationIds([...saved.layout, ...saved.pages.flatMap(page => page.layout)], new Set(connected.map(row => row.id)));
    if (!orphans.size) return;
    const removed = await tx.select({ id: removedIntegration.id }).from(removedIntegration)
      .where(and(eq(removedIntegration.homeId, homeId), eq(removedIntegration.kind, kind), inArray(removedIntegration.id, [...orphans])));
    if (removed.length !== 1) return;
    const from = `${removed[0].id}:`;
    const to = `${integrationId}:`;
    const has = (column: AnyColumn) => sql`strpos(${column}::text, ${from}) > 0`;
    const text = (column: AnyColumn) => sql`replace(${column}, ${from}, ${to})`;
    const json = (column: AnyColumn) => sql`replace(${column}::text, ${from}, ${to})::jsonb`;
    await tx.update(preference).set({ layout: json(preference.layout), pages: json(preference.pages), bedtime: json(preference.bedtime) }).where(eq(preference.userId, homeId));
    await tx.update(scene).set({ actions: json(scene.actions) }).where(and(eq(scene.userId, homeId), has(scene.actions)));
    await tx.update(automation).set({ trigger: json(automation.trigger), conditions: json(automation.conditions), actions: json(automation.actions) })
      .where(and(eq(automation.userId, homeId), or(has(automation.trigger), has(automation.conditions), has(automation.actions))));
    await tx.update(widgetItem).set({ data: json(widgetItem.data) }).where(and(eq(widgetItem.userId, homeId), has(widgetItem.data)));
    await tx.update(deviceOverride).set({ deviceId: text(deviceOverride.deviceId), camera: text(deviceOverride.camera) })
      .where(and(eq(deviceOverride.userId, homeId), or(has(deviceOverride.deviceId), has(deviceOverride.camera))));
    await tx.update(fanTimer).set({ deviceId: text(fanTimer.deviceId) }).where(and(eq(fanTimer.userId, homeId), has(fanTimer.deviceId)));
    await tx.update(deviceTimer).set({ deviceId: text(deviceTimer.deviceId) }).where(and(eq(deviceTimer.userId, homeId), has(deviceTimer.deviceId)));
    await tx.delete(removedIntegration).where(eq(removedIntegration.id, removed[0].id));
  });
}
