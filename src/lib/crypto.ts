import { createCipheriv, createDecipheriv, createHmac, hkdfSync, randomBytes, timingSafeEqual } from "node:crypto";

const VERSION = "v1";
const keys = new Map<string, Buffer>();

/** Derived from BETTER_AUTH_SECRET so self-hosters manage one secret; the HKDF label keeps each use distinct from session signing. */
function derivedKey(label: string) {
  const kept = keys.get(label);
  if (kept) return kept;
  const secret = process.env.BETTER_AUTH_SECRET;
  if (!secret) throw new Error("BETTER_AUTH_SECRET is not set");
  const key = Buffer.from(hkdfSync("sha256", secret, "hearth", label, 32));
  keys.set(label, key);
  return key;
}

const secretKey = () => derivedKey("integration-secrets");

/** A signature for a link Hearth hands out to something that cannot sign in, such as a speaker fetching a song. */
export const signLink = (value: string) => createHmac("sha256", derivedKey("signed-links")).update(value).digest("base64url");

export function verifyLink(value: string, signature: string) {
  const expected = Buffer.from(signLink(value)), given = Buffer.from(signature);
  return expected.length === given.length && timingSafeEqual(expected, given);
}

/**
 * The bearer token Home Assistant sends to `/api/v1/hooks/state` for one home: the home id and its HMAC. It is derived,
 * so nothing is stored, and it changes only with BETTER_AUTH_SECRET.
 */
export const webhookToken = (homeId: string) => `${homeId}.${createHmac("sha256", derivedKey("state-webhook")).update(homeId).digest("base64url")}`;

/** The home a webhook token was made for, or null when it is not one this server made. */
export function webhookHome(token: string) {
  const split = token.lastIndexOf(".");
  if (split < 1) return null;
  const homeId = token.slice(0, split);
  const expected = Buffer.from(webhookToken(homeId)), given = Buffer.from(token);
  return expected.length === given.length && timingSafeEqual(expected, given) ? homeId : null;
}

export function seal(value: unknown): string {
  const iv = randomBytes(12);
  const cipher = createCipheriv("aes-256-gcm", secretKey(), iv);
  const data = Buffer.concat([cipher.update(JSON.stringify(value), "utf8"), cipher.final()]);
  return [VERSION, iv, cipher.getAuthTag(), data].map(part => typeof part === "string" ? part : part.toString("base64url")).join(".");
}

/** The sealed value, or null when it was sealed under another BETTER_AUTH_SECRET and has to be entered again. */
export function unsealOrNull<T>(token: string): T | null {
  try {
    return unseal<T>(token);
  } catch {
    return null;
  }
}

export function unseal<T>(token: string): T {
  const [version, iv, tag, data] = token.split(".");
  if (version !== VERSION || !iv || !tag || !data) throw new Error("Unrecognised sealed value");
  const decipher = createDecipheriv("aes-256-gcm", secretKey(), Buffer.from(iv, "base64url"));
  decipher.setAuthTag(Buffer.from(tag, "base64url"));
  const plain = Buffer.concat([decipher.update(Buffer.from(data, "base64url")), decipher.final()]).toString("utf8");
  return JSON.parse(plain) as T;
}
