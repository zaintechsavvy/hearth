import { unreachableMessage } from "./reach";
import { supervisorToken } from "./supervisor";
import { IntegrationError } from "./types";

export interface HomeAssistantTokens {
  token: string;
  refreshToken: string;
  clientId: string;
  /** When the access token runs out, in epoch milliseconds. */
  expiresAt: number;
}

/** A long-lived token, a sign in's tokens, or the Supervisor's token when Hearth runs as an add-on. */
export type HomeAssistantAccess = ({ url: string; token: string } & Partial<HomeAssistantTokens>) | { url: string; supervisor: true };

/** Where a sign in the native app started ends, which its web authentication session catches. */
export const NATIVE_RETURN = "hearth://ha-connected";

/** Holds the state between sending someone to Home Assistant and Home Assistant sending them back. */
export const SIGN_IN_COOKIE = "hearth_ha_sign_in";

export const COOKIE_PATH = "/api/integrations/home-assistant";

/** Home Assistant identifies Hearth by its address, IndieAuth style, and only sends people back to the same host. */
export const clientIdFor = (origin: string) => `${origin}/`;
export const redirectUriFor = (origin: string) => `${origin}${COOKIE_PATH}/callback`;

const base = (url: string) => new URL(url.endsWith("/") ? url : `${url}/`);

export function authorizeUrl(url: string, { clientId, redirectUri, state }: { clientId: string; redirectUri: string; state: string }) {
  const target = new URL("auth/authorize", base(url));
  target.search = new URLSearchParams({ client_id: clientId, redirect_uri: redirectUri, state }).toString();
  return target.toString();
}

async function grant(url: string, body: Record<string, string>) {
  let response: Response;
  try {
    response = await fetch(new URL("auth/token", base(url)), { method: "POST", body: new URLSearchParams(body), cache: "no-store", signal: AbortSignal.timeout(8000) });
  } catch {
    throw new IntegrationError(unreachableMessage("Home Assistant", base(url)));
  }
  if (response.status === 400 || response.status === 403) throw new IntegrationError("Home Assistant signed Hearth out. Sign in with Home Assistant again from Settings, Connections.");
  if (!response.ok) throw new IntegrationError(`Home Assistant answered with ${response.status} ${response.statusText}.`);
  return response.json() as Promise<{ access_token: string; expires_in: number; refresh_token?: string }>;
}

export async function exchangeCode(url: string, code: string, clientId: string, now = Date.now()): Promise<HomeAssistantTokens> {
  const answer = await grant(url, { grant_type: "authorization_code", code, client_id: clientId });
  if (!answer.refresh_token) throw new IntegrationError("Home Assistant did not hand Hearth a sign in. Try again.");
  return { token: answer.access_token, refreshToken: answer.refresh_token, clientId, expiresAt: now + answer.expires_in * 1000 };
}

const registry = globalThis as unknown as { hearthHassTokens?: Map<string, { token: string; expiresAt: number }>; hearthHassRefreshing?: Map<string, Promise<string>> };
const fresh = registry.hearthHassTokens ??= new Map();
const refreshing = registry.hearthHassRefreshing ??= new Map();

/** Renews a minute early, so a request never leaves with a token about to lapse. */
const MARGIN_MS = 60_000;

/**
 * The access token to send Home Assistant now. A long-lived token is used as it is; a sign in's access token is renewed
 * with its refresh token once it runs out, once per server however many requests ask at the same moment.
 */
export function homeAssistantToken(config: HomeAssistantAccess): () => Promise<string> {
  if ("supervisor" in config) return async () => supervisorToken();
  const { url, token, refreshToken, clientId } = config;
  if (!refreshToken || !clientId) return async () => token;
  return async () => {
    const kept = fresh.get(refreshToken) ?? { token, expiresAt: config.expiresAt ?? 0 };
    if (kept.expiresAt - MARGIN_MS > Date.now()) return kept.token;
    const running = refreshing.get(refreshToken);
    if (running) return running;
    const renewal = grant(url, { grant_type: "refresh_token", refresh_token: refreshToken, client_id: clientId })
      .then(answer => {
        fresh.set(refreshToken, { token: answer.access_token, expiresAt: Date.now() + answer.expires_in * 1000 });
        return answer.access_token;
      })
      .finally(() => refreshing.delete(refreshToken));
    refreshing.set(refreshToken, renewal);
    return renewal;
  };
}
