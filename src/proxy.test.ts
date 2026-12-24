import { NextRequest } from "next/server";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { proxy } from "./proxy";

const visit = (path: string) => proxy(new NextRequest(`https://hearth.example${path}`));
const passes = (response: Response) => response.headers.get("x-middleware-next") === "1";

beforeEach(() => vi.stubEnv("BETTER_AUTH_SECRET", "x".repeat(32)));
afterEach(() => vi.unstubAllEnvs());

describe("a site-only Hearth", () => {
  beforeEach(() => vi.stubEnv("HEARTH_SITE_ONLY", "true"));

  it("serves the landing page, docs, and demo", () => {
    for (const path of ["/", "/demo", "/guide", "/how-it-works", "/install", "/integrations", "/integrations/home-assistant", "/privacy", "/support"]) {
      expect(passes(visit(path)), path).toBe(true);
    }
  });

  it("sends app pages and sign in to the install guide", () => {
    for (const path of ["/dashboard", "/settings", "/welcome", "/sign-in", "/sign-up", "/setup", "/join/abc"]) {
      const response = visit(path);
      expect(response.status, path).toBe(307);
      expect(response.headers.get("location"), path).toBe("https://hearth.example/install");
    }
  });

  it("refuses the API", () => {
    for (const path of ["/api/home", "/api/home/stream", "/api/auth/sign-up/email", "/api/cron/sweep", "/api/v1/relay/apns/extra"]) expect(visit(path).status, path).toBe(404);
  });

  it("keeps the push relay for self-hosted servers", () => {
    expect(passes(visit("/api/v1/relay/apns"))).toBe(true);
  });

  it("needs no database or sign in settings", () => {
    vi.stubEnv("BETTER_AUTH_SECRET", "");
    vi.stubEnv("VERCEL", "1");
    expect(passes(visit("/"))).toBe(true);
  });
});

describe("a full Hearth", () => {
  it("lets sign in through and sends a signed-out visitor to it", () => {
    expect(passes(visit("/sign-in"))).toBe(true);
    expect(passes(visit("/api/home"))).toBe(true);
    expect(visit("/dashboard").headers.get("location")).toBe("https://hearth.example/sign-in");
  });

  it("ignores HEARTH_SITE_ONLY unless it is true", () => {
    vi.stubEnv("HEARTH_SITE_ONLY", "false");
    expect(passes(visit("/sign-up"))).toBe(true);
  });
});
