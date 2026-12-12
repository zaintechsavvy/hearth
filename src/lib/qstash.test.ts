import { createHash, createHmac } from "node:crypto";
import { describe, expect, it } from "vitest";
import { qstashConfig, verifySignature } from "./qstash";

const TARGET = "https://hearth.example/api/timers/fire";
const BODY = JSON.stringify({ homeId: "home", deviceId: "ha:fan.hall", on: false, timerId: "t1" });
const KEYS = ["sig_current", "sig_next"];
const NOW = 1_800_000_000_000;

const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");

function sign(key: string, claims: Record<string, unknown> = {}, header: object = { alg: "HS256", typ: "JWT" }) {
  const seconds = NOW / 1000;
  const payload = { iss: "Upstash", sub: TARGET, iat: seconds, nbf: seconds, exp: seconds + 300, jti: "jwt_1", body: createHash("sha256").update(BODY).digest("base64url"), ...claims };
  const unsigned = `${encode(header)}.${encode(payload)}`;
  return `${unsigned}.${createHmac("sha256", key).update(unsigned).digest("base64url")}`;
}

describe("verifySignature", () => {
  it("accepts a token signed with either key", () => {
    expect(verifySignature(sign("sig_current"), BODY, TARGET, KEYS, NOW)).toBe(true);
    expect(verifySignature(sign("sig_next"), BODY, TARGET, KEYS, NOW)).toBe(true);
  });

  it("accepts a padded body hash", () => {
    expect(verifySignature(sign("sig_current", { body: `${createHash("sha256").update(BODY).digest("base64url")}=` }), BODY, TARGET, KEYS, NOW)).toBe(true);
  });

  it("rejects a missing, malformed, or foreign token", () => {
    expect(verifySignature(null, BODY, TARGET, KEYS, NOW)).toBe(false);
    expect(verifySignature("not.a-jwt", BODY, TARGET, KEYS, NOW)).toBe(false);
    expect(verifySignature(sign("someone_else"), BODY, TARGET, KEYS, NOW)).toBe(false);
  });

  it("rejects a body that was changed", () => {
    expect(verifySignature(sign("sig_current"), BODY.replace("false", "true"), TARGET, KEYS, NOW)).toBe(false);
  });

  it("rejects the wrong issuer, address, or algorithm", () => {
    expect(verifySignature(sign("sig_current", { iss: "Someone" }), BODY, TARGET, KEYS, NOW)).toBe(false);
    expect(verifySignature(sign("sig_current", { sub: "https://elsewhere.example/api/timers/fire" }), BODY, TARGET, KEYS, NOW)).toBe(false);
    expect(verifySignature(sign("sig_current", {}, { alg: "none" }), BODY, TARGET, KEYS, NOW)).toBe(false);
  });

  it("rejects an expired or not yet valid token", () => {
    expect(verifySignature(sign("sig_current"), BODY, TARGET, KEYS, NOW + 301_000)).toBe(false);
    expect(verifySignature(sign("sig_current", { nbf: NOW / 1000 + 120 }), BODY, TARGET, KEYS, NOW)).toBe(false);
    expect(verifySignature(sign("sig_current", { exp: undefined }), BODY, TARGET, KEYS, NOW)).toBe(false);
  });
});

describe("qstashConfig", () => {
  it("needs all three settings", () => {
    expect(qstashConfig({ QSTASH_TOKEN: "t", QSTASH_CURRENT_SIGNING_KEY: "c" })).toBeNull();
    expect(qstashConfig({ QSTASH_TOKEN: "t", QSTASH_CURRENT_SIGNING_KEY: "c", QSTASH_NEXT_SIGNING_KEY: "n" }))
      .toEqual({ token: "t", signingKeys: ["c", "n"], api: "https://qstash.upstash.io" });
  });
});
