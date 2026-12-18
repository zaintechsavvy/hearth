/** An adapter as Home Assistant's `network` WebSocket command lists it. */
export interface NetworkAdapter {
  name: string;
  ipv4?: { address: string }[];
}

const DEFAULT_PORT = "3000";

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

/** Where Hearth answers at `ip`, on the port it was opened at. */
export function awayOrigin(ip: string, opened: string) {
  let port = DEFAULT_PORT;
  try {
    port = new URL(opened).port || DEFAULT_PORT;
  } catch {}
  return `http://${ip}:${port}`;
}
