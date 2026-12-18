import { describe, expect, it } from "vitest";
import { lightMode, siteOnly } from "./light-mode";

describe("lightMode", () => {
  it("is off on a self-hosted server", () => {
    expect(lightMode({})).toBe(false);
  });

  it("is on on Vercel", () => {
    expect(lightMode({ VERCEL: "1" })).toBe(true);
  });

  it("follows HEARTH_LIGHT either way", () => {
    expect(lightMode({ HEARTH_LIGHT: "true" })).toBe(true);
    expect(lightMode({ VERCEL: "1", HEARTH_LIGHT: "false" })).toBe(false);
    expect(lightMode({ VERCEL: "1", HEARTH_LIGHT: "" })).toBe(true);
  });
});

describe("siteOnly", () => {
  it("is off unless asked for", () => {
    expect(siteOnly({})).toBe(false);
    expect(siteOnly({ VERCEL: "1" })).toBe(false);
    expect(siteOnly({ HEARTH_SITE_ONLY: "true" })).toBe(true);
  });
});
