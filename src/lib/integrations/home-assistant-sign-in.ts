import "server-only";
import { and, eq } from "drizzle-orm";
import { NextResponse } from "next/server";
import { z } from "zod";
import { seal, unseal, unsealOrNull } from "@/lib/crypto";
import { db } from "@/lib/db";
import { integration } from "@/lib/db/schema";
import { NATIVE_RETURN, type HomeAssistantTokens } from "./home-assistant-auth";
import { adoptKeptTiles } from "./kept-tiles";
import { createProvider } from "./registry";
import type { IntegrationConfig } from "./types";

/** How long the native app's sign in address works before it has to ask for another. */
const TICKET_MS = 2 * 60_000;

export const signInInput = z.object({
  url: z.url({ protocol: /^https?$/, error: "Enter a full address, like http://homeassistant.local:8123" }).transform(url => url.replace(/\/+$/, "")),
  name: z.string().trim().max(60).optional().transform(name => name || "Home Assistant"),
});

interface Ticket { homeId: string; url: string; name: string; expires: number }

export const makeTicket = (homeId: string, input: z.infer<typeof signInInput>) => seal({ homeId, ...input, expires: Date.now() + TICKET_MS } satisfies Ticket);

export function readTicket(value: string | null): Ticket | null {
  try {
    const ticket = value ? unseal<Ticket>(value) : null;
    return ticket && ticket.expires > Date.now() ? ticket : null;
  } catch {
    return null;
  }
}

/** Ends a sign in: back to the app's `hearth://ha-connected`, or for the browser to `next`, or a page saying what went wrong. */
export function finish(native: boolean, origin: string, outcome: { id: string; next?: string | null } | { error: string }) {
  if (native) return new Response(null, { status: 307, headers: { location: `${NATIVE_RETURN}?${new URLSearchParams("error" in outcome ? { error: outcome.error } : { id: outcome.id })}` } });
  if ("error" in outcome) return new Response(`Home Assistant did not connect. ${outcome.error}`, { status: 400, headers: { "content-type": "text/plain; charset=utf-8" } });
  return NextResponse.redirect(new URL(outcome.next ?? "/settings#connections", origin));
}

/** Saves a signed-in Home Assistant once it answers, replacing the sign in of a connection to the same address. */
export async function saveHomeAssistant(homeId: string, name: string, url: string, tokens: HomeAssistantTokens) {
  const config: IntegrationConfig = { kind: "home-assistant", url, ...tokens };
  const rows = await db.select().from(integration).where(and(eq(integration.userId, homeId), eq(integration.kind, "home-assistant")));
  const readable = rows.map(row => ({ row, config: unsealOrNull<{ url: string }>(row.config) }));
  const unreadable = readable.filter(entry => !entry.config);
  const same = readable.find(entry => entry.config?.url.replace(/\/+$/, "") === url)?.row ?? (unreadable.length === 1 ? unreadable[0].row : undefined);
  const row = { id: same?.id ?? crypto.randomUUID(), userId: homeId, kind: config.kind, name: same?.name ?? name, config: seal(config), createdAt: same?.createdAt ?? new Date() };
  await createProvider(row).check();
  if (same) await db.update(integration).set({ config: row.config }).where(eq(integration.id, same.id));
  else {
    await db.insert(integration).values(row);
    await adoptKeptTiles(homeId, row.id, row.kind);
  }
  return row.id;
}
