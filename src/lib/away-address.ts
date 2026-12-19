import { Resolver } from "node:dns/promises";
import { request } from "node:https";
import type { LookupFunction } from "node:net";

/** An adapter as Home Assistant's `network` WebSocket command lists it. */
export interface NetworkAdapter {
  name: string;
  ipv4?: { address: string }[];
}

const DEFAULT_PORT = "3000";

/** The server setting that holds the away address the owner typed, which takes the place of the one Hearth finds. */
export const awaySettingKey = (homeId: string) => `away_address:${homeId}`;

const inTailnet = (host: string) => {
  const octets = host.match(/^100\.(\d+)\.\d+\.\d+$/);
  return Boolean(octets && Number(octets[1]) >= 64 && Number(octets[1]) <= 127);
};

/** The host's Tailscale IPv4: one in Tailscale's 100.64.0.0/10 range, from a `tailscale*` adapter when there is a choice, else any address on one. */
export function tailscaleIp(adapters: NetworkAdapter[]) {
  const addresses = adapters.flatMap(adapter => (adapter.ipv4 ?? []).map(({ address }) => ({ address, named: adapter.name.startsWith("tailscale") })));
  return (addresses.find(item => item.named && inTailnet(item.address)) ?? addresses.find(item => inTailnet(item.address)) ?? addresses.find(item => item.named))?.address ?? null;
}

/** The origin `opened` if it is already on a tailnet, by a 100.64.0.0/10 address or a `.ts.net` name. */
export function tailnetOrigin(opened: string) {
  try {
    const { hostname, origin } = new URL(opened);
    return inTailnet(hostname) || hostname.toLowerCase().endsWith(".ts.net") ? origin : null;
  } catch {
    return null;
  }
}

/** How the tailnet reaches this Hearth's host: its MagicDNS name when one resolves, else its IP, and whether Tailscale Serve puts Hearth on https there. */
export interface TailnetHost {
  host: string;
  secure: boolean;
}

/** Tailscale's resolver, which answers reverse lookups of tailnet addresses with their MagicDNS names. */
const TAILSCALE_DNS = "100.100.100.100";
const LOOKUP_MS = 1500;
const PROBE_MS = 3000;

/** The `.ts.net` name of a tailnet IP, asked of Tailscale's resolver, then the system's. */
async function magicDnsName(ip: string) {
  for (const servers of [[TAILSCALE_DNS], null]) {
    const resolver = new Resolver({ timeout: LOOKUP_MS, tries: 1 });
    if (servers) resolver.setServers(servers);
    const names = await resolver.reverse(ip).catch(() => []);
    const name = names.map(one => one.replace(/\.$/, "").toLowerCase()).find(one => one.endsWith(".ts.net"));
    if (name) return name;
  }
  return null;
}

/**
 * Whether Hearth answers at `https://name`, connecting to `ip` directly: the container cannot resolve MagicDNS names,
 * and Tailscale Serve often puts Home Assistant there instead, so it checks for Hearth's manifest.
 */
function servesHearth(name: string, ip: string) {
  return new Promise<boolean>(resolve => {
    const lookup: LookupFunction = (_host, options, done) => options.all ? done(null, [{ address: ip, family: 4 }]) : done(null, ip, 4);
    const ask = request({ host: name, path: "/manifest.webmanifest", lookup, timeout: PROBE_MS, headers: { accept: "application/manifest+json" } }, response => {
      let body = "";
      response.setEncoding("utf8");
      response.on("data", (chunk: string) => { if (body.length < 65_536) body += chunk; });
      response.on("end", () => {
        try {
          resolve(response.statusCode === 200 && JSON.parse(body).name === "Hearth");
        } catch {
          resolve(false);
        }
      });
    });
    ask.on("timeout", () => ask.destroy());
    ask.on("error", () => resolve(false));
    ask.end();
  });
}

/** How to reach `ip` across the tailnet: https on its MagicDNS name when Hearth answers there, else that name, else the IP. */
export async function tailnetHost(ip: string, { lookup = magicDnsName, probe = servesHearth }: { lookup?: (ip: string) => Promise<string | null>; probe?: (name: string, ip: string) => Promise<boolean> } = {}): Promise<TailnetHost> {
  const name = await lookup(ip).catch(() => null);
  if (!name) return { host: ip, secure: false };
  return { host: name, secure: await probe(name, ip).catch(() => false) };
}

/** Where Hearth answers at `found`: https as Tailscale Serve offers it, else plain http on the port it was opened at. */
export function awayOrigin(found: TailnetHost, opened: string) {
  if (found.secure) return `https://${found.host}`;
  let port = DEFAULT_PORT;
  try {
    port = new URL(opened).port || DEFAULT_PORT;
  } catch {}
  return `http://${found.host}:${port}`;
}

/** An away address someone typed, as an origin, or null when it is not an http or https address. */
export function normalizeAway(value: string) {
  const text = value.trim();
  if (!text) return null;
  try {
    const url = new URL(/^[a-z][a-z0-9+.-]*:\/\//i.test(text) ? text : `http://${text}`);
    return /^https?:$/.test(url.protocol) && url.hostname ? url.origin : null;
  } catch {
    return null;
  }
}
