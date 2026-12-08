import { and, eq } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/lib/db";
import { widgetItem } from "@/lib/db/schema";
import { isFavourite } from "@/lib/devices/speakers";
import { getHome } from "@/lib/session";
import { deleteWidgetItem, saveWidgetItem } from "@/lib/widget-actions";

const input = z.object({ name: z.string().trim().min(1).max(200), on: z.boolean() });

/** Stars or unstars a speaker for the native app, as the web's speaker picker does. Starring twice or unstarring a speaker not starred changes nothing. */
export async function POST(request: Request) {
  const home = await getHome();
  if (!home) return Response.json({ error: "Sign in to continue." }, { status: 401 });
  const parsed = input.safeParse(await request.json().catch(() => null));
  if (!parsed.success) return new Response(null, { status: 400 });
  const { name, on } = parsed.data;
  const rows = await db.select({ id: widgetItem.id, data: widgetItem.data }).from(widgetItem).where(and(eq(widgetItem.userId, home.homeId), eq(widgetItem.kind, "speaker")));
  const starred = rows.filter(row => isFavourite([String(row.data.name)], name));
  const results = on ? (starred.length ? [] : [await saveWidgetItem("speaker", { name })]) : await Promise.all(starred.map(row => deleteWidgetItem(row.id)));
  const failed = results.find(result => !result.ok);
  if (failed && !failed.ok) return Response.json({ error: failed.error }, { status: 403 });
  return new Response(null, { status: 204 });
}
