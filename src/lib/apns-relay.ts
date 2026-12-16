import { z } from "zod";

/** APNs refuses a payload over 4 KB for alerts and Live Activities alike. */
export const RELAY_MAX_PAYLOAD = 4096;

const relayRequest = z.object({
  token: z.string().regex(/^[0-9a-f]{64,400}$/i).transform(token => token.toLowerCase()),
  environment: z.enum(["sandbox", "production"]),
  type: z.enum(["alert", "liveactivity"]),
  payload: z.object({ aps: z.record(z.string(), z.unknown()) }).catchall(z.unknown()),
  collapseId: z.string().max(64).optional(),
});

export type RelayRequest = z.infer<typeof relayRequest>;

/** A relayed push as a self-hosted server sends it, or why it is refused. The body is read as text so its size is checked before parsing. */
export function parseRelayRequest(body: string): { ok: true; value: RelayRequest } | { ok: false; status: 400 | 413; reason: string } {
  if (Buffer.byteLength(body) > RELAY_MAX_PAYLOAD * 2) return { ok: false, status: 413, reason: "PayloadTooLarge" };
  let json: unknown;
  try { json = JSON.parse(body); } catch { return { ok: false, status: 400, reason: "InvalidRequest" }; }
  const parsed = relayRequest.safeParse(json);
  if (!parsed.success) return { ok: false, status: 400, reason: "InvalidRequest" };
  if (Buffer.byteLength(JSON.stringify(parsed.data.payload)) > RELAY_MAX_PAYLOAD) return { ok: false, status: 413, reason: "PayloadTooLarge" };
  return { ok: true, value: parsed.data };
}

/** A fixed-window counter per key, held in memory, so each server instance limits on its own. */
export function rateLimiter(limit: number, windowMs: number) {
  const windows = new Map<string, { start: number; count: number }>();
  return (key: string, now = Date.now()) => {
    if (windows.size > 10_000) for (const [kept, value] of windows) if (now - value.start >= windowMs) windows.delete(kept);
    const current = windows.get(key);
    if (!current || now - current.start >= windowMs) {
      windows.set(key, { start: now, count: 1 });
      return true;
    }
    current.count += 1;
    return current.count <= limit;
  };
}
