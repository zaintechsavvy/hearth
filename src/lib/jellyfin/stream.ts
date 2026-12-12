import { signLink, verifyLink } from "@/lib/crypto";
import { IntegrationError } from "@/lib/integrations/types";
import { jellyfinBase } from "@/lib/music/sources";

/** How long a speaker may fetch a song it was handed: a long queue plays for hours. */
export const STREAM_TTL_MS = 12 * 3_600_000;

const signed = (integrationId: string, itemId: string, expires: number) => `${integrationId}/${itemId}/${expires}`;

/**
 * A song's address for a speaker on the home network: Hearth's own route, signed so the speaker needs no session and
 * Jellyfin's token never leaves Hearth. Speakers cannot reach a Hearth that only listens on this machine.
 */
export function streamUrl(origin: string, integrationId: string, itemId: string, now = Date.now()) {
  const { hostname } = new URL(origin);
  if (/^(localhost|127\.\d+\.\d+\.\d+|\[::1\])$/i.test(hostname)) {
    throw new IntegrationError("Speakers cannot reach Hearth at localhost. Set BETTER_AUTH_URL to an address your speakers can reach, such as http://192.168.1.10:3000.");
  }
  const expires = now + STREAM_TTL_MS;
  const params = new URLSearchParams({ expires: String(expires), signature: signLink(signed(integrationId, itemId, expires)) });
  return `${origin}${jellyfinBase(integrationId)}/stream/${encodeURIComponent(itemId)}?${params}`;
}

export function validStream(integrationId: string, itemId: string, params: URLSearchParams, now = Date.now()) {
  const expires = Number(params.get("expires")), signature = params.get("signature") ?? "";
  return Number.isSafeInteger(expires) && expires > now && expires <= now + STREAM_TTL_MS && verifyLink(signed(integrationId, itemId, expires), signature);
}
