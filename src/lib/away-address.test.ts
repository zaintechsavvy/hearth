import { describe, expect, it } from "vitest";
import { awayOrigin, tailnetOrigin, tailscaleIp } from "./away-address";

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

  it("uses the port Hearth was opened at, or 3000", () => {
    expect(awayOrigin("100.101.102.103", "http://192.168.1.20:8080")).toBe("http://100.101.102.103:8080");
    expect(awayOrigin("100.101.102.103", "http://homeassistant.local:3000")).toBe("http://100.101.102.103:3000");
    expect(awayOrigin("100.101.102.103", "https://hearth.example.com")).toBe("http://100.101.102.103:3000");
    expect(awayOrigin("100.101.102.103", "not a url")).toBe("http://100.101.102.103:3000");
  });

  it("takes an address already on the tailnet as the away address", () => {
    expect(tailnetOrigin("http://100.101.102.103:3000")).toBe("http://100.101.102.103:3000");
    expect(tailnetOrigin("https://hearth.tail1234.ts.net")).toBe("https://hearth.tail1234.ts.net");
    expect(tailnetOrigin("http://192.168.1.20:3000")).toBeNull();
    expect(tailnetOrigin("http://100.128.0.1:3000")).toBeNull();
    expect(tailnetOrigin("")).toBeNull();
  });
});
