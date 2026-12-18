import { describe, expect, it } from "vitest";
import { lanOrigin, requestOrigin } from "./lan-origin";
import { appOrigin } from "./spotify/auth";

const LAN = { HEARTH_TRUST_LAN: "true" };

describe("home network origins", () => {
  it.each([
    "http://10.0.0.83:3000", "http://172.16.4.2:3000", "http://172.31.255.1", "http://192.168.1.10:3000", "http://127.0.0.1:3000", "http://localhost:3000",
    "http://169.254.10.20:3000", "http://[fd12:3456::1]:3000", "http://[fe80::1]:3000", "http://[::1]:3000", "http://homeassistant.local:3000",
    "http://100.101.102.103:3000", "https://hearth.tail1234.ts.net",
  ])("trusts %s", url => {
    expect(lanOrigin(url, LAN)).toBe(new URL(url).origin);
  });

  it.each([
    "https://hearth.example.com", "http://8.8.8.8:3000", "http://172.32.0.1", "http://192.169.1.1", "http://100.128.0.1", "http://[2001:db8::1]:3000",
    "ftp://192.168.1.10", "not a url", "",
  ])("does not trust %s", url => {
    expect(lanOrigin(url, LAN)).toBeNull();
  });

  it("trusts nothing unless asked to", () => {
    expect(lanOrigin("http://192.168.1.10:3000", {})).toBeNull();
  });

  it("sends people back to the home network address they opened Hearth at, over BETTER_AUTH_URL", () => {
    expect(appOrigin("http://10.0.0.83:3000/api/x", { ...LAN, BETTER_AUTH_URL: "http://homeassistant.local:3000" })).toBe("http://10.0.0.83:3000");
    expect(appOrigin("http://hearth.example.com/api/x", { ...LAN, BETTER_AUTH_URL: "https://hearth.example.com" })).toBe("https://hearth.example.com");
    expect(appOrigin("http://10.0.0.83:3000/api/x", { BETTER_AUTH_URL: "https://hearth.example.com" })).toBe("https://hearth.example.com");
  });

  it("reads where a request was sent from its Host header, not the address the server listens on", () => {
    const at = (headers: Record<string, string>) => requestOrigin(new Request("http://[::]:3000/api/x", { headers }));
    expect(at({ host: "10.0.0.83:3000" })).toBe("http://10.0.0.83:3000");
    expect(at({ host: "10.0.0.83:3000", "x-forwarded-host": "hearth.example.com" })).toBe("https://hearth.example.com");
    expect(at({ "x-forwarded-host": "hearth.example.com", "x-forwarded-proto": "http" })).toBe("http://hearth.example.com");
    expect(at({ host: "bad host" })).toBe("http://[::]:3000");
  });
});
