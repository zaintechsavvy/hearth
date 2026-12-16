import { sign } from "node:crypto";
import http2 from "node:http2";
import type { LiveActivityState } from "@/lib/db/schema";

type Env = Record<string, string | undefined>;
export type ApnsEnvironment = "sandbox" | "production";

export interface ApnsKeyConfig {
  key: string;
  keyId: string;
  teamId: string;
  bundleId: string;
  /** Sends every push to this host; otherwise each token goes to the environment its build registered with. */
  environment: ApnsEnvironment | null;
}

/** A Hearth deployment holding Apple's key that sends pushes on behalf of servers without one. */
export interface ApnsRelayConfig {
  relay: string;
}

export type ApnsConfig = ApnsKeyConfig | ApnsRelayConfig;

export const DEFAULT_PUSH_RELAY = "https://hearth-kappa-six.vercel.app";

/** Apple's key, or the relay when the server has none; null only when `HEARTH_PUSH_RELAY=off`, so the app keeps its activities itself. */
export function apnsConfig(env: Env = process.env): ApnsConfig | null {
  const key = apnsKeyConfig(env);
  if (key) return key;
  const relay = env.HEARTH_PUSH_RELAY || DEFAULT_PUSH_RELAY;
  return relay === "off" ? null : { relay: relay.replace(/\/+$/, "") };
}

/** Apple's token auth key and the app it signs for, or null when the server has none. */
export function apnsKeyConfig(env: Env = process.env): ApnsKeyConfig | null {
  const { APNS_KEY: key, APNS_KEY_ID: keyId, APNS_TEAM_ID: teamId } = env;
  if (!key || !keyId || !teamId) return null;
  const environment = env.APNS_ENV === "sandbox" || env.APNS_ENV === "production" ? env.APNS_ENV : null;
  // Hosts that cannot hold a newline in a variable keep the .p8 file's newlines as `\n`.
  return { key: key.replace(/\\n/g, "\n"), keyId, teamId, bundleId: env.APNS_BUNDLE_ID || "com.zaintechsavvy.hearth", environment };
}

/** APNs refuses a token older than an hour and throttles one renewed more often than every 20 minutes. */
const JWT_TTL_MS = 50 * 60_000;
interface ApnsState {
  jwt?: { value: string; at: number; keyId: string };
  sessions: Map<string, http2.ClientHttp2Session>;
}
const registry = globalThis as unknown as { hearthApns?: ApnsState };
const state: ApnsState = registry.hearthApns ??= { sessions: new Map() };

/** The provider token: an ES256 JWT over the team and issue time, signed with the .p8 key. */
export function signJwt(config: Pick<ApnsKeyConfig, "key" | "keyId" | "teamId">, now = Date.now()) {
  const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const unsigned = `${encode({ alg: "ES256", kid: config.keyId })}.${encode({ iss: config.teamId, iat: Math.floor(now / 1000) })}`;
  const signature = sign("sha256", Buffer.from(unsigned), { key: config.key, dsaEncoding: "ieee-p1363" });
  return `${unsigned}.${signature.toString("base64url")}`;
}

function providerToken(config: ApnsKeyConfig, now = Date.now()) {
  const kept = state.jwt;
  if (kept && kept.keyId === config.keyId && now - kept.at < JWT_TTL_MS) return kept.value;
  const value = signJwt(config, now);
  state.jwt = { value, at: now, keyId: config.keyId };
  return value;
}

export const apnsHost = (environment: ApnsEnvironment) => environment === "production" ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com";

function session(host: string) {
  const open = state.sessions.get(host);
  if (open && !open.closed && !open.destroyed) return open;
  const created = http2.connect(host);
  created.on("error", () => state.sessions.delete(host));
  created.on("close", () => state.sessions.delete(host));
  created.unref();
  state.sessions.set(host, created);
  return created;
}

export interface ApnsMessage {
  token: string;
  environment: ApnsEnvironment;
  type: "alert" | "liveactivity";
  payload: object;
  collapseId?: string;
}

export interface ApnsResult {
  status: number;
  reason?: string;
}

/** Whether APNs said the token will never work again, so it should be forgotten. */
export const isGone = (result: ApnsResult) => result.status === 410 || (result.status === 400 && (result.reason === "BadDeviceToken" || result.reason === "DeviceTokenNotForTopic"));

const TIMEOUT_MS = 10_000;

/** Sends one push, directly or through the relay, and answers with APNs' status and reason; it never throws for a refusal. */
export function sendApns(config: ApnsConfig, message: ApnsMessage): Promise<ApnsResult> {
  return "relay" in config ? relayApns(config.relay, message) : sendDirect(config, message);
}

async function relayApns(relay: string, message: ApnsMessage): Promise<ApnsResult> {
  try {
    const response = await fetch(`${relay}/api/v1/relay/apns`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ token: message.token, environment: message.environment, type: message.type, payload: message.payload, collapseId: message.collapseId }),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    const body = await response.json().catch(() => null) as { reason?: string } | null;
    return { status: response.status, reason: body?.reason };
  } catch (error) {
    return { status: 0, reason: error instanceof Error ? error.message : "Could not reach the push relay" };
  }
}

function sendDirect(config: ApnsKeyConfig, message: ApnsMessage): Promise<ApnsResult> {
  const topic = message.type === "liveactivity" ? `${config.bundleId}.push-type.liveactivity` : config.bundleId;
  const headers: http2.OutgoingHttpHeaders = {
    ":method": "POST",
    ":path": `/3/device/${message.token}`,
    authorization: `bearer ${providerToken(config)}`,
    "apns-topic": topic,
    "apns-push-type": message.type,
    "apns-priority": "10",
    "apns-expiration": String(Math.floor(Date.now() / 1000) + 3600),
    "content-type": "application/json",
    ...(message.collapseId ? { "apns-collapse-id": message.collapseId.slice(0, 64) } : {}),
  };
  return new Promise(resolve => {
    let request: http2.ClientHttp2Stream;
    try {
      request = session(apnsHost(config.environment ?? message.environment)).request(headers);
    } catch (error) {
      resolve({ status: 0, reason: error instanceof Error ? error.message : "Could not connect" });
      return;
    }
    let status = 0, body = "";
    request.setTimeout(TIMEOUT_MS, () => request.close(http2.constants.NGHTTP2_CANCEL));
    request.on("response", response => { status = Number(response[":status"]); });
    request.setEncoding("utf8");
    request.on("data", chunk => { body += chunk; });
    request.on("end", () => {
      let reason: string | undefined;
      try { reason = body ? (JSON.parse(body) as { reason?: string }).reason : undefined; } catch { reason = body; }
      resolve({ status, reason });
    });
    request.on("error", error => resolve({ status: 0, reason: error.message }));
    request.end(JSON.stringify(message.payload));
  });
}

/** Seconds since 2001-01-01, how ActivityKit's default JSONDecoder reads a `Date` in `content-state`. */
const referenceSeconds = (iso: string) => Date.parse(iso) / 1000 - 978_307_200;
const unixSeconds = (date: Date) => Math.floor(date.getTime() / 1000);

/** `HearthActivity.ContentState` as the widget decodes it: every key it declares, `endsAt` only when there is one. */
export function contentState(state: LiveActivityState) {
  return { state: state.state, since: referenceSeconds(state.since), ...(state.endsAt ? { endsAt: referenceSeconds(state.endsAt) } : {}), moving: state.moving };
}

/** An `update` or `end` for one Live Activity. An end stays on the Lock Screen until `dismissAt`. */
export function liveActivityPayload(event: "update" | "end", state: LiveActivityState, options: { now: Date; staleAt?: Date; dismissAt?: Date }) {
  return {
    aps: {
      timestamp: unixSeconds(options.now),
      event,
      "content-state": contentState(state),
      ...(options.staleAt ? { "stale-date": unixSeconds(options.staleAt) } : {}),
      ...(event === "end" && options.dismissAt ? { "dismissal-date": unixSeconds(options.dismissAt) } : {}),
    },
  };
}

export interface AlertMessage {
  title: string;
  body: string;
  tag?: string;
  /** The Hearth device it is about, which the app's notification actions act on. */
  deviceId?: string;
  /** A camera whose still the notification service extension attaches. */
  cameraId?: string;
  /** One of the app's notification categories, for its actions. */
  category?: string;
  urgent?: boolean;
}

/** An alert in the shape the app's `HomeAlert.content` makes locally, so actions and grouping match. */
export function alertPayload(message: AlertMessage) {
  return {
    aps: {
      alert: { title: message.title, body: message.body },
      sound: "default",
      "thread-id": message.deviceId ?? message.tag ?? "hearth",
      ...(message.category ? { category: message.category } : {}),
      ...(message.urgent ? { "interruption-level": "time-sensitive" } : {}),
      ...(message.cameraId ? { "mutable-content": 1 } : {}),
    },
    ...(message.deviceId ? { deviceId: message.deviceId } : {}),
    ...(message.cameraId ? { cameraId: message.cameraId } : {}),
  };
}
