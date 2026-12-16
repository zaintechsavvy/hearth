import { EventEmitter } from "node:events";
import { generateKeyPairSync, verify } from "node:crypto";
import { beforeEach, describe, expect, it, vi } from "vitest";

const requests: { headers: Record<string, string>; body: string; host: string }[] = [];
let reply = { status: 200, body: "" };

vi.mock("node:http2", () => {
  const connect = (host: string) => Object.assign(new EventEmitter(), {
    closed: false,
    destroyed: false,
    unref() {},
    request(headers: Record<string, string>) {
      const stream = Object.assign(new EventEmitter(), {
        setTimeout() {},
        setEncoding() {},
        close() {},
        end(body: string) {
          requests.push({ headers, body, host });
          queueMicrotask(() => {
            stream.emit("response", { ":status": reply.status });
            if (reply.body) stream.emit("data", reply.body);
            stream.emit("end");
          });
        },
      });
      return stream;
    },
  });
  return { default: { connect, constants: { NGHTTP2_CANCEL: 8 } } };
});

const { alertPayload, apnsConfig, apnsKeyConfig, contentState, isGone, liveActivityPayload, sendApns, signJwt } = await import("./apns");

const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
const pem = privateKey.export({ type: "pkcs8", format: "pem" }).toString();
const config = { key: pem, keyId: "ABC123DEFG", teamId: "TEAM123456", bundleId: "com.zaintechsavvy.hearth", environment: null };

beforeEach(() => {
  requests.length = 0;
  reply = { status: 200, body: "" };
});

describe("apnsConfig", () => {
  it("needs the key, its id and the team, and otherwise uses the relay unless it is off", () => {
    expect(apnsConfig({ APNS_KEY: pem, APNS_KEY_ID: "K" })).toEqual({ relay: "https://hearth-kappa-six.vercel.app" });
    expect(apnsConfig({ HEARTH_PUSH_RELAY: "https://relay.example.com/" })).toEqual({ relay: "https://relay.example.com" });
    expect(apnsConfig({ HEARTH_PUSH_RELAY: "off" })).toBeNull();
    expect(apnsConfig({ APNS_KEY: pem, APNS_KEY_ID: "K", APNS_TEAM_ID: "T" })).toMatchObject({ bundleId: "com.zaintechsavvy.hearth", environment: null });
  });

  it("restores newlines a host kept escaped and reads the environment", () => {
    const parsed = apnsKeyConfig({ APNS_KEY: "-----BEGIN PRIVATE KEY-----\\nabc\\n-----END PRIVATE KEY-----", APNS_KEY_ID: "K", APNS_TEAM_ID: "T", APNS_ENV: "production", APNS_BUNDLE_ID: "com.example.app" });
    expect(parsed?.key).toBe("-----BEGIN PRIVATE KEY-----\nabc\n-----END PRIVATE KEY-----");
    expect(parsed).toMatchObject({ environment: "production", bundleId: "com.example.app" });
  });
});

describe("signJwt", () => {
  it("signs an ES256 token over the team and issue time that the public key verifies", () => {
    const token = signJwt(config, Date.UTC(2026, 11, 16, 12));
    const [header, claims, signature] = token.split(".");
    expect(JSON.parse(Buffer.from(header, "base64url").toString())).toEqual({ alg: "ES256", kid: "ABC123DEFG" });
    expect(JSON.parse(Buffer.from(claims, "base64url").toString())).toEqual({ iss: "TEAM123456", iat: Date.UTC(2026, 11, 16, 12) / 1000 });
    const raw = Buffer.from(signature, "base64url");
    expect(raw).toHaveLength(64);
    expect(verify("sha256", Buffer.from(`${header}.${claims}`), { key: publicKey, dsaEncoding: "ieee-p1363" }, raw)).toBe(true);
  });
});

describe("payloads", () => {
  it("writes dates in content-state as seconds since 2001, with every key the Swift type declares", () => {
    expect(contentState({ state: "Open", since: "2001-01-01T00:01:00.000Z", moving: false })).toEqual({ state: "Open", since: 60, moving: false });
    expect(contentState({ state: "Running", since: "2001-01-01T00:00:00.000Z", endsAt: "2001-01-01T00:10:00.000Z", moving: false }).endsAt).toBe(600);
  });

  it("builds an update with a stale date and an end with a dismissal date", () => {
    const now = new Date("2026-12-16T12:00:00Z"), later = new Date("2026-12-16T13:00:00Z");
    const update = liveActivityPayload("update", { state: "Open", since: now.toISOString(), moving: false }, { now, staleAt: later, dismissAt: later });
    expect(update.aps).toMatchObject({ event: "update", timestamp: now.getTime() / 1000, "stale-date": later.getTime() / 1000 });
    expect(update.aps).not.toHaveProperty("dismissal-date");
    const end = liveActivityPayload("end", { state: "Closed", since: now.toISOString(), moving: false }, { now, dismissAt: later });
    expect(end.aps).toMatchObject({ event: "end", "dismissal-date": later.getTime() / 1000, "content-state": { state: "Closed" } });
  });

  it("carries the device and camera an alert's actions need", () => {
    expect(alertPayload({ title: "Someone is at the door", body: "Front door", deviceId: "ha:event.door", cameraId: "ha:event.door", category: "doorbell", urgent: true })).toEqual({
      aps: { alert: { title: "Someone is at the door", body: "Front door" }, sound: "default", "thread-id": "ha:event.door", category: "doorbell", "interruption-level": "time-sensitive", "mutable-content": 1 },
      deviceId: "ha:event.door",
      cameraId: "ha:event.door",
    });
  });
});

describe("sendApns", () => {
  it("posts a Live Activity to its topic on the token's own environment", async () => {
    const result = await sendApns(config, { token: "ab12", environment: "sandbox", type: "liveactivity", payload: { aps: {} } });
    expect(result).toEqual({ status: 200, reason: undefined });
    const [sent] = requests;
    expect(sent.host).toBe("https://api.sandbox.push.apple.com");
    expect(sent.headers).toMatchObject({ ":path": "/3/device/ab12", "apns-topic": "com.zaintechsavvy.hearth.push-type.liveactivity", "apns-push-type": "liveactivity", "apns-priority": "10" });
    expect(sent.headers.authorization).toMatch(/^bearer [\w-]+\.[\w-]+\.[\w-]+$/);
    expect(JSON.parse(sent.body)).toEqual({ aps: {} });
  });

  it("sends alerts to the bundle topic and lets APNS_ENV choose the host", async () => {
    await sendApns({ ...config, environment: "production" }, { token: "cd34", environment: "sandbox", type: "alert", payload: {}, collapseId: "open-garage" });
    expect(requests[0].host).toBe("https://api.push.apple.com");
    expect(requests[0].headers).toMatchObject({ "apns-topic": "com.zaintechsavvy.hearth", "apns-push-type": "alert", "apns-collapse-id": "open-garage" });
  });

  it("reports why APNs refused, and which refusals mean the token is gone", async () => {
    reply = { status: 410, body: JSON.stringify({ reason: "Unregistered" }) };
    const gone = await sendApns(config, { token: "ef56", environment: "sandbox", type: "alert", payload: {} });
    expect(gone).toEqual({ status: 410, reason: "Unregistered" });
    expect(isGone(gone)).toBe(true);
    expect(isGone({ status: 400, reason: "BadDeviceToken" })).toBe(true);
    expect(isGone({ status: 429, reason: "TooManyRequests" })).toBe(false);
  });

  it("forwards to the relay without a key, passing on its status so a gone token is still forgotten", async () => {
    const fetched = vi.fn<(url: string, init: RequestInit) => Promise<Response>>(async () => Response.json({ reason: "Unregistered" }, { status: 410 }));
    vi.stubGlobal("fetch", fetched);
    const result = await sendApns({ relay: "https://relay.example.com" }, { token: "ab12", environment: "production", type: "alert", payload: { aps: {} }, collapseId: "c" });
    vi.unstubAllGlobals();
    expect(result).toEqual({ status: 410, reason: "Unregistered" });
    expect(requests).toHaveLength(0);
    expect(fetched.mock.calls[0][0]).toBe("https://relay.example.com/api/v1/relay/apns");
    expect(JSON.parse(String(fetched.mock.calls[0][1].body))).toEqual({ token: "ab12", environment: "production", type: "alert", payload: { aps: {} }, collapseId: "c" });
  });
});
