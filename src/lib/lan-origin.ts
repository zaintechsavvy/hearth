import { isHomeNetworkHost } from "@/lib/integrations/reach";

type Env = Record<string, string | undefined>;

/** Whether Hearth accepts any address on the home network or a tailnet, as the Home Assistant add-on does. */
export const trustsLan = (env: Env = process.env) => env.HEARTH_TRUST_LAN === "true";

/** The origin of `url` when Hearth trusts the home network and `url` is on it or on a tailnet, otherwise null. */
export function lanOrigin(url: string | null | undefined, env: Env = process.env) {
  if (!url || !trustsLan(env)) return null;
  try {
    const { protocol, hostname, origin } = new URL(url);
    return /^https?:$/.test(protocol) && (isHomeNetworkHost(hostname) || hostname.toLowerCase().endsWith(".ts.net")) ? origin : null;
  } catch {
    return null;
  }
}

/** The address a request was sent to. Next builds `request.url` from the address the server listens on, so this reads the Host header. */
export function requestOrigin(request: Request) {
  const { headers } = request;
  const forwarded = headers.get("x-forwarded-host");
  try {
    return new URL(`${headers.get("x-forwarded-proto")?.split(",")[0].trim() ?? (forwarded ? "https" : "http")}://${forwarded ?? headers.get("host")}`).origin;
  } catch {
    return new URL(request.url).origin;
  }
}
