import type { ActivitySource } from "@/lib/activity-types";

/** How long after a command a matching change is credited to whoever sent it. */
const WINDOW_MS = 20_000;

export interface Credit {
  by: string;
  source: ActivitySource;
}

const registry = globalThis as unknown as { hearthAttribution?: Map<string, Credit & { at: number }> };
const recent = registry.hearthAttribution ??= new Map();

/** Remembers who just sent a device a command, and from where, so the activity log can say "by Sam" or "by the Evening scene". */
export function noteCommand(userId: string, deviceId: string, by: string, source: ActivitySource = "hearth") {
  recent.set(`${userId}:${deviceId}`, { by, source, at: Date.now() });
}

export function creditFor(userId: string, deviceId: string, at: number): Credit | null {
  const entry = recent.get(`${userId}:${deviceId}`);
  if (!entry || at - entry.at > WINDOW_MS) return null;
  recent.delete(`${userId}:${deviceId}`);
  return { by: entry.by, source: entry.source };
}
