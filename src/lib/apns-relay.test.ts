import { describe, expect, it } from "vitest";
import { RELAY_MAX_PAYLOAD, parseRelayRequest, rateLimiter } from "./apns-relay";

const token = "ab".repeat(32);
const body = (overrides: object = {}) => JSON.stringify({ token, environment: "production", type: "alert", payload: { aps: { alert: { title: "Garage", body: "Open" } } }, ...overrides });

describe("parseRelayRequest", () => {
  it("accepts an alert or Live Activity push and lowercases the token", () => {
    const parsed = parseRelayRequest(body({ token: token.toUpperCase(), type: "liveactivity", collapseId: "garage" }));
    expect(parsed).toMatchObject({ ok: true, value: { token, type: "liveactivity", collapseId: "garage" } });
  });

  it("refuses other push types, bad tokens, payloads without aps, and anything not JSON", () => {
    for (const bad of [body({ type: "background" }), body({ token: "xyz" }), body({ environment: "staging" }), body({ payload: { hello: 1 } }), "nope"]) {
      expect(parseRelayRequest(bad)).toMatchObject({ ok: false, status: 400 });
    }
  });

  it("refuses a payload over 4 KB", () => {
    const big = body({ payload: { aps: {}, filler: "x".repeat(RELAY_MAX_PAYLOAD) } });
    expect(parseRelayRequest(big)).toMatchObject({ ok: false, status: 413 });
  });

  it("does not let a caller choose the topic", () => {
    const parsed = parseRelayRequest(body({ topic: "com.example.other", bundleId: "com.example.other" }));
    expect(parsed.ok && Object.keys(parsed.value)).toEqual(["token", "environment", "type", "payload"]);
  });
});

describe("rateLimiter", () => {
  it("allows the limit per key per window, then resets", () => {
    const allow = rateLimiter(2, 1000);
    expect([allow("a", 0), allow("a", 10), allow("a", 20), allow("b", 20)]).toEqual([true, true, false, true]);
    expect(allow("a", 1000)).toBe(true);
  });
});
