import "server-only";
import type { EventFile, EventGroup } from "@/lib/cameras/camera-events";
import { unreachableMessage } from "../reach";
import { IntegrationError, WebRtcUnsupportedError, type DeviceList, type Provider, type WebRtcAnswer } from "../types";
import { CAMERA_NAME, EVENT_ID, labelsFor, mapFrigateCamera, parseFrigateConfig, parseFrigateEvents } from "./mapping";

interface FrigateConfig {
  url: string;
  username?: string;
  password?: string;
  token?: string;
}

const HLS_PART = /^(playlist\.m3u8|init\.mp4|segment\.(ts|m4s))$/;
const HLS_QUERY = ["id", "n"];

/** Frigate's login tokens by server and user, shared across requests so each one does not sign in again. */
const sessions = new Map<string, Promise<string>>();

/**
 * Frigate NVR over its HTTP API. Port 5000 needs no sign in; the authenticated port (8971) takes a username and
 * password, exchanged at `/api/login` for the `frigate_token` cookie, or a token sent as a bearer token. Live video
 * comes from Frigate's go2rtc, which it serves under `/live/webrtc/` and `/api/go2rtc/`.
 */
export class FrigateProvider implements Provider {
  private readonly base: URL;

  constructor(private readonly integrationId: string, private readonly config: FrigateConfig) {
    this.base = new URL(config.url.endsWith("/") ? config.url : `${config.url}/`);
  }

  private get sessionKey() {
    return `${this.base.href}\n${this.config.username ?? ""}`;
  }

  private async login() {
    const { username, password } = this.config;
    let response: Response;
    try {
      response = await fetch(new URL("api/login", this.base), {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ user: username, password }),
        cache: "no-store",
        signal: AbortSignal.timeout(8000),
      });
    } catch {
      throw new IntegrationError(unreachableMessage("Frigate", this.base));
    }
    if (response.status === 401 || response.status === 400) throw new IntegrationError("Frigate refused the username or password.");
    if (response.status === 429) throw new IntegrationError("Frigate is limiting sign ins. Try again in a minute.");
    if (!response.ok) throw new IntegrationError(`Frigate answered the sign in with ${response.status}.`);
    const token = response.headers.getSetCookie().map(cookie => cookie.match(/^frigate_token=([^;]+)/)?.[1]).find(Boolean);
    if (!token) throw new IntegrationError("Frigate accepted the sign in but sent no session. Use its authenticated port, usually 8971.");
    return token;
  }

  private async authHeaders(): Promise<Record<string, string>> {
    if (this.config.token) return { Authorization: `Bearer ${this.config.token}` };
    if (!this.config.username) return {};
    let session = sessions.get(this.sessionKey);
    if (!session) {
      session = this.login();
      sessions.set(this.sessionKey, session);
      session.catch(() => sessions.delete(this.sessionKey));
    }
    return { Cookie: `frigate_token=${await session}` };
  }

  /** Signs in again once when a saved session has expired. */
  private async fetch(path: string, init: RequestInit = {}, retried = false): Promise<Response> {
    let response: Response;
    try {
      response = await fetch(new URL(path, this.base), {
        ...init,
        headers: { ...init.headers as Record<string, string>, ...await this.authHeaders() },
        cache: "no-store",
        signal: init.signal ?? AbortSignal.timeout(8000),
      });
    } catch (error) {
      if (error instanceof IntegrationError) throw error;
      throw new IntegrationError(unreachableMessage("Frigate", this.base));
    }
    if (response.status === 401 && this.config.username && !retried) {
      sessions.delete(this.sessionKey);
      return this.fetch(path, init, true);
    }
    if (response.status === 401) throw new IntegrationError(this.config.token ? "Frigate rejected the token." : "Frigate asks for a username and password on this port.");
    return response;
  }

  private async json(path: string) {
    const response = await this.fetch(path);
    if (!response.ok) throw new IntegrationError(`Frigate answered with ${response.status} ${response.statusText}.`);
    return response.json() as Promise<unknown>;
  }

  private async cameras() {
    return parseFrigateConfig(await this.json("api/config"));
  }

  private async findCamera(nativeId: string) {
    if (!CAMERA_NAME.test(nativeId)) throw new IntegrationError("That is not a Frigate camera.");
    const camera = (await this.cameras()).find(item => item.id === nativeId);
    if (!camera) throw new IntegrationError("Frigate no longer has this camera.");
    return camera;
  }

  private async restream(nativeId: string) {
    const { stream } = await this.findCamera(nativeId);
    if (!stream) throw new WebRtcUnsupportedError("This camera has no go2rtc restream in Frigate.");
    return stream;
  }

  async check() {
    await this.json("api/config");
  }

  async listDevices(): Promise<DeviceList> {
    return { devices: (await this.cameras()).map(camera => mapFrigateCamera(this.integrationId, camera)), unsupported: {} };
  }

  async execute(): Promise<void> {
    throw new IntegrationError("Frigate cameras have nothing to control.");
  }

  async camera(nativeId: string, mode: "stream" | "snapshot", signal: AbortSignal) {
    if (!CAMERA_NAME.test(nativeId)) throw new IntegrationError("That is not a Frigate camera.");
    return this.fetch(mode === "stream" ? `api/${nativeId}?fps=5&height=720` : `api/${nativeId}/latest.jpg`, { signal });
  }

  async cameraWebRtcConfig(nativeId: string) {
    return { supported: (await this.findCamera(nativeId)).stream !== null, iceServers: [] };
  }

  /** go2rtc answers a complete offer over HTTP; it has no trickle ICE there, so no candidates follow. */
  async cameraWebRtc(nativeId: string, offer: string): Promise<WebRtcAnswer> {
    const stream = await this.restream(nativeId);
    const response = await this.fetch(`live/webrtc/api/webrtc?${new URLSearchParams({ src: stream })}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ type: "offer", sdp: offer }),
    });
    if (response.status === 403 || response.status === 404 || response.status === 405) throw new WebRtcUnsupportedError("Frigate does not accept WebRTC offers over HTTP.");
    if (!response.ok) throw new IntegrationError(`Frigate could not start the stream (${response.status}).`);
    const body = await response.json().catch(() => null) as { sdp?: string } | null;
    if (!body?.sdp) throw new IntegrationError("Frigate sent an empty answer.");
    return { answer: body.sdp, candidates: [], close: () => {}, onCandidate: () => {}, ended: new Promise(() => {}) };
  }

  /** go2rtc's fMP4 HLS, with G.711 and PCM sound repacked as FLAC as `StreamRelay.hls` asks. The camera rides in the path, so the playlists' relative `hls/<part>` addresses come back through `cameraHlsFetch`. */
  async cameraHls(nativeId: string) {
    await this.restream(nativeId);
    return `/api/hls/${nativeId}/stream.m3u8`;
  }

  async cameraHlsFetch(path: string, search: string, signal: AbortSignal) {
    const [camera, ...rest] = path.startsWith("/api/hls/") ? path.slice("/api/hls/".length).split("/") : [];
    if (!camera || !CAMERA_NAME.test(camera)) throw new IntegrationError("Not a stream address.");
    if (rest.length === 1 && rest[0] === "stream.m3u8") {
      return this.fetch(`api/go2rtc/stream.m3u8?${new URLSearchParams({ src: await this.restream(camera), mp4: "flac" })}`, { signal });
    }
    if (rest.length !== 2 || rest[0] !== "hls" || !HLS_PART.test(rest[1])) throw new IntegrationError("Not a stream address.");
    const query = new URLSearchParams(search);
    const passed = new URLSearchParams(HLS_QUERY.flatMap(key => query.has(key) ? [[key, query.get(key)!]] : []));
    return this.fetch(`api/go2rtc/hls/${rest[1]}?${passed}`, { signal });
  }

  async cameraEvents(nativeId: string, groups: EventGroup[], limit: number) {
    const camera = await this.findCamera(nativeId);
    const query = new URLSearchParams({ cameras: camera.id, limit: String(limit), include_thumbnails: "0" });
    if (groups.length) query.set("labels", labelsFor(groups).join(","));
    return parseFrigateEvents(await this.json(`api/events?${query}`), new Map([[camera.id, camera.name]]));
  }

  async cameraEventMedia(nativeId: string, eventId: string, file: EventFile, { range, height, signal }: { range: string | null; height: number | null; signal: AbortSignal }) {
    if (!CAMERA_NAME.test(nativeId) || !EVENT_ID.test(eventId)) throw new IntegrationError("That is not a Frigate event.");
    const event = await this.fetch(`api/events/${eventId}`);
    if (event.status === 404) throw new IntegrationError("Frigate no longer has this event.");
    const owner = (await event.json().catch(() => null) as { camera?: unknown } | null)?.camera;
    if (owner !== nativeId) throw new IntegrationError("That event is from another camera.");
    const query = file === "snapshot.jpg" && height ? `?${new URLSearchParams({ height: String(height) })}` : "";
    return this.fetch(`api/events/${eventId}/${file}${query}`, { headers: range ? { Range: range } : {}, signal });
  }
}
