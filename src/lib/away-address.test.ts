import { describe, expect, it } from "vitest";
import { awayOrigin, normalizeAway, tailnetHost, tailnetOrigin, tailscaleIp } from "./away-address";

const lan = { name: "enp2s0", ipv4: [{ address: "192.168.1.20" }] };
const docker = { name: "docker0", ipv4: [{ address: "172.30.32.1" }] };

describe("away addresses", () => {
  it("picks the tailscale adapter's address", () => {
    expect(tailscaleIp([lan, docker, { name: "tailscale0", ipv4: [{ address: "100.101.102.103" }] }])).toBe("100.101.102.103");
  });

  it("picks an address in Tailscale's range on an adapter with another name", () => {
    expect(tailscaleIp([lan, { name: "ts-home", ipv4: [{ address: "100.64.0.7" }] }])).toBe("100.64.0.7");
  });

  it("prefers the tailscale adapter over another in the range", () => {
    expect(tailscaleIp([{ name: "wg0", ipv4: [{ address: "100.70.0.1" }] }, { name: "tailscale0", ipv4: [{ address: "100.80.0.2" }] }])).toBe("100.80.0.2");
  });

  it("finds nothing without Tailscale", () => {
    expect(tailscaleIp([lan, docker, { name: "cgnat", ipv4: [{ address: "100.128.0.1" }] }, { name: "wlan0" }])).toBeNull();
    expect(tailscaleIp([{ name: "tailscale0", ipv4: [] }])).toBeNull();
    expect(tailscaleIp([])).toBeNull();
  });

  it("uses https where Tailscale Serve offers Hearth, else the port Hearth was opened at, or 3000", () => {
    const name = { host: "home.tail1234.ts.net", secure: false };
    expect(awayOrigin({ ...name, secure: true }, "http://192.168.1.20:8080")).toBe("https://home.tail1234.ts.net");
    expect(awayOrigin(name, "http://192.168.1.20:8080")).toBe("http://home.tail1234.ts.net:8080");
    expect(awayOrigin({ host: "100.101.102.103", secure: false }, "http://homeassistant.local:3000")).toBe("http://100.101.102.103:3000");
    expect(awayOrigin(name, "https://hearth.example.com")).toBe("http://home.tail1234.ts.net:3000");
    expect(awayOrigin(name, "not a url")).toBe("http://home.tail1234.ts.net:3000");
  });

  it("names the tailnet address by MagicDNS, checking that Hearth answers on https there", async () => {
    const lookup = async () => "home.tail1234.ts.net";
    expect(await tailnetHost("100.101.102.103", { lookup, probe: async () => true })).toEqual({ host: "home.tail1234.ts.net", secure: true });
    expect(await tailnetHost("100.101.102.103", { lookup, probe: async () => false })).toEqual({ host: "home.tail1234.ts.net", secure: false });
    expect(await tailnetHost("100.101.102.103", { lookup: async () => null, probe: async () => true })).toEqual({ host: "100.101.102.103", secure: false });
    expect(await tailnetHost("100.101.102.103", { lookup: async () => { throw new Error("no resolver"); } })).toEqual({ host: "100.101.102.103", secure: false });
  });

  it("reads a typed away address as an origin", () => {
    expect(normalizeAway(" https://home.tail1234.ts.net/dashboard ")).toBe("https://home.tail1234.ts.net");
    expect(normalizeAway("home.tail1234.ts.net:3000")).toBe("http://home.tail1234.ts.net:3000");
    expect(normalizeAway("ftp://home")).toBeNull();
    expect(normalizeAway("")).toBeNull();
  });

  it("takes an address already on the tailnet as the away address", () => {
    expect(tailnetOrigin("http://100.101.102.103:3000")).toBe("http://100.101.102.103:3000");
    expect(tailnetOrigin("https://hearth.tail1234.ts.net")).toBe("https://hearth.tail1234.ts.net");
    expect(tailnetOrigin("http://192.168.1.20:3000")).toBeNull();
    expect(tailnetOrigin("http://100.128.0.1:3000")).toBeNull();
    expect(tailnetOrigin("")).toBeNull();
  });
});
