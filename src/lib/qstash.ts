import { createHash, createHmac, timingSafeEqual } from "node:crypto";

type Env = Record<string, string | undefined>;

export interface QStashConfig {
  token: string;
  signingKeys: [string, string];
  api: string;
}

export const QSTASH_ENV = ["QSTASH_TOKEN", "QSTASH_CURRENT_SIGNING_KEY", "QSTASH_NEXT_SIGNING_KEY"] as const;

export function qstashConfig(env: Env = process.env): QStashConfig | null {
  const { QSTASH_TOKEN: token, QSTASH_CURRENT_SIGNING_KEY: current, QSTASH_NEXT_SIGNING_KEY: next } = env;
  if (!token || !current || !next) return null;
  return { token, signingKeys: [current, next], api: (env.QSTASH_URL || "https://qstash.upstash.io").replace(/\/+$/, "") };
}

/** Asks QStash to POST `body` as JSON to `url` once `seconds` pass. */
export async function publishLater(config: QStashConfig, url: string, body: unknown, seconds: number) {
  const response = await fetch(`${config.api}/v2/publish/${url}`, {
    method: "POST",
    headers: { authorization: `Bearer ${config.token}`, "content-type": "application/json", "upstash-delay": `${seconds}s` },
    body: JSON.stringify(body),
  });
  if (!response.ok) throw new Error(`QStash answered ${response.status}: ${await response.text()}`);
}

const NBF_LEEWAY_SECONDS = 30;

/**
 * Checks QStash's `Upstash-Signature`: an HS256 JWT signed with the current or next signing key, issued by Upstash
 * for exactly `url`, still valid, and carrying the base64url SHA-256 of the raw body.
 */
export function verifySignature(signature: string | null, body: string, url: string, keys: readonly string[], now = Date.now()) {
  const parts = signature?.split(".");
  if (parts?.length !== 3) return false;
  const [header, payload, mac] = parts;
  const given = Buffer.from(mac, "base64url");
  const signed = keys.some(key => {
    const expected = createHmac("sha256", key).update(`${header}.${payload}`).digest();
    return expected.length === given.length && timingSafeEqual(expected, given);
  });
  if (!signed) return false;
  try {
    const { alg } = JSON.parse(Buffer.from(header, "base64url").toString());
    const claims = JSON.parse(Buffer.from(payload, "base64url").toString());
    const seconds = now / 1000;
    const hash = createHash("sha256").update(body).digest("base64url");
    return alg === "HS256" && claims.iss === "Upstash" && claims.sub === url
      && typeof claims.exp === "number" && seconds <= claims.exp
      && (typeof claims.nbf !== "number" || seconds + NBF_LEEWAY_SECONDS >= claims.nbf)
      && typeof claims.body === "string" && claims.body.replace(/=+$/, "") === hash;
  } catch {
    return false;
  }
}
