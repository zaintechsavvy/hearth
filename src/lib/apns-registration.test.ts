import { describe, expect, it } from "vitest";
import { apnsRegistration } from "@/lib/apns-registration";

const token = "AB".repeat(32);

describe("apnsRegistration", () => {
  it("lowercases the token and labels an unnamed device", () => {
    expect(apnsRegistration.parse({ token, environment: "sandbox", bundleId: "com.example.hearth" }))
      .toEqual({ token: token.toLowerCase(), environment: "sandbox", bundleId: "com.example.hearth", label: "iPhone" });
  });

  it("refuses tokens that are not hex and unknown environments", () => {
    expect(apnsRegistration.safeParse({ token: "not-a-token", environment: "sandbox", bundleId: "com.example.hearth" }).success).toBe(false);
    expect(apnsRegistration.safeParse({ token, environment: "staging", bundleId: "com.example.hearth" }).success).toBe(false);
  });
});
