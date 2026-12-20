import type { TemperatureUnit } from "@/lib/devices/types";
import type { HassState } from "./home-assistant";
import { IntegrationError, type DeviceHardware } from "./types";

type Result = { type: "result"; id: number; success: boolean; result?: unknown; error?: { code?: string; message?: string } };
type Message =
  | { type: "auth_required" | "auth_ok" }
  | { type: "auth_invalid"; message?: string }
  | Result
  | { type: "event"; id: number; event: unknown }
  | { type: "pong"; id: number };

interface StateChanged {
  event_type: string;
  data: { entity_id: string; new_state?: HassState | null };
}

interface Waiter {
  result: (message: Result) => void;
  /** Present for commands that keep sending events after their result, such as a camera's WebRTC session. */
  event?: (event: unknown) => void;
}

export interface LiveRequest<T> {
  result: T;
  /** Ends the subscription and lets the connection close when nothing else needs it. */
  close: () => void;
}

export class HomeAssistantCommandError extends IntegrationError {
  constructor(message: string, readonly code?: string) {
    super(message);
  }
}

export interface EntityEntry {
  entity_id: string;
  name: string | null;
  original_name: string | null;
  has_entity_name: boolean;
  device_id: string | null;
  entity_category: string | null;
  hidden_by: string | null;
  platform: string;
}

export interface DeviceEntry {
  id: string;
  name: string | null;
  name_by_user: string | null;
  serial_number?: string | null;
  manufacturer?: string | null;
  model?: string | null;
}

/** Each entity that belongs to a device, with that device's hardware, from Home Assistant's entity and device registries. */
export function hardwareOf(entities: readonly Pick<EntityEntry, "entity_id" | "device_id">[], devices: readonly DeviceEntry[]): DeviceHardware[] {
  const byId = new Map(devices.map(device => [device.id, device]));
  return entities.flatMap(entity => {
    const device = entity.device_id ? byId.get(entity.device_id) : undefined;
    return device ? [{ nativeId: entity.entity_id, device: device.id, serial: device.serial_number || null, manufacturer: device.manufacturer || null, model: device.model || null, name: device.name || null }] : [];
  });
}

/** Only domains Hearth shows wake listeners; the rest (updates, numbers, device trackers) change often and matter to no tile. */
const WATCHED = new Set(["light", "switch", "input_boolean", "fan", "climate", "lock", "cover", "binary_sensor", "sensor", "camera", "event", "scene", "script", "button", "input_button", "media_player"]);
const RECONNECT_MIN_MS = 2000;
const RECONNECT_MAX_MS = 30_000;
const IDLE_CLOSE_MS = 60_000;
const COMMAND_TIMEOUT_MS = 10_000;
/** Registry changes come in bursts, such as an integration reloading, so the registries are read again once they settle. */
const REGISTRY_SETTLE_MS = 1000;
/** A ping every so often proves the connection is still there; anything heard from Home Assistant counts. */
const PING_MS = 20_000;
/**
 * How long without a word before the mirror is no longer trusted. A serverless host freezes the process between
 * requests, and a socket that died meanwhile still reads as open when it thaws, with every state as it was then.
 */
const STALE_MS = 45_000;
/**
 * Integrations whose battery, Thread, or Bluetooth accessories read as unavailable between polls while still taking
 * commands, so unavailable from one means nothing until a command fails.
 */
const DOZING = new Set(["homekit_controller"]);

export const webSocketUrl = (baseUrl: string) => {
  const url = new URL("api/websocket", baseUrl.endsWith("/") ? baseUrl : `${baseUrl}/`);
  url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
  return url.toString();
};

/**
 * A mirror of Home Assistant's state machine over its WebSocket API: authenticate, load every state once,
 * then apply `state_changed` events. Open only while something listens, and reconnects with backoff.
 */
export class HomeAssistantLive {
  private socket: WebSocket | null = null;
  private sequence = 0;
  private readonly states = new Map<string, HassState>();
  /** Entities Home Assistant files under settings or diagnostics, or hides. */
  readonly auxiliary = new Set<string>();
  /** The integration behind each entity, such as `spotify` or `cast`. */
  readonly platforms = new Map<string, string>();
  private readonly entries = new Map<string, EntityEntry>();
  private readonly devices = new Map<string, DeviceEntry>();
  /** Each entity's last friendly name, which Home Assistant leaves out of some unavailable states. */
  private readonly lastNames = new Map<string, string>();
  /** Each entity's last state other than unavailable, kept across reconnects. */
  private readonly lastReal = new Map<string, HassState>();
  private readonly listeners = new Set<() => void>();
  private readonly waiting = new Map<number, Waiter>();
  private ready = false;
  private retryMs = RECONNECT_MIN_MS;
  private retryTimer?: ReturnType<typeof setTimeout>;
  private idleTimer?: ReturnType<typeof setTimeout>;
  private pingTimer?: ReturnType<typeof setInterval>;
  private registryTimer?: ReturnType<typeof setTimeout>;
  private heardAt = 0;
  unit: TemperatureUnit = "C";
  error: string | null = null;

  constructor(private readonly baseUrl: string, private readonly token: string | (() => Promise<string>)) {}

  /** The latest states, or null until the first full load has arrived, or while the connection may have gone. */
  snapshot(): HassState[] | null {
    return this.fresh() ? [...this.states.values()] : null;
  }

  /** One entity's latest state, or undefined until the first full load has arrived, or while the connection may have gone. */
  state(entityId: string): HassState | null | undefined {
    return this.fresh() ? this.states.get(entityId) ?? null : undefined;
  }

  /** The name Home Assistant gives an entity, worked out from its registries as Home Assistant does, so it holds while the entity is unavailable. */
  registeredName(entityId: string): string | null {
    const entry = this.entries.get(entityId);
    const device = entry?.device_id ? this.devices.get(entry.device_id) : undefined;
    const deviceName = device?.name_by_user || device?.name;
    return (entry && (entry.name || (entry.has_entity_name && deviceName ? [deviceName, entry.original_name].filter(Boolean).join(" ") : entry.original_name))) || null;
  }

  /** The hardware behind each entity, or null until both registries have arrived, or while the connection may have gone. */
  hardware(): DeviceHardware[] | null {
    return this.fresh() && this.entries.size && this.devices.size ? hardwareOf([...this.entries.values()], [...this.devices.values()]) : null;
  }

  lastName(entityId: string) {
    return this.lastNames.get(entityId) ?? null;
  }

  /** The state to show: a dozing accessory's last real one while it reads unavailable, or the state itself. */
  shown(state: HassState): HassState {
    if (state.state !== "unavailable" || !DOZING.has(this.platforms.get(state.entity_id) ?? "")) return state;
    return this.lastReal.get(state.entity_id) ?? state;
  }

  private remember(state: HassState) {
    const name = state.attributes.friendly_name;
    if (typeof name === "string" && name) this.lastNames.set(state.entity_id, name);
    if (state.state !== "unavailable") this.lastReal.set(state.entity_id, state);
  }

  /** Whether the mirror is loaded and heard from lately; a quiet one is dropped and opened afresh if anything listens. */
  private fresh() {
    if (!this.ready) return false;
    if (this.socket?.readyState === WebSocket.OPEN && Date.now() - this.heardAt < STALE_MS) return true;
    this.reopen();
    return false;
  }

  private reopen() {
    const socket = this.socket;
    this.socket = null;
    this.ready = false;
    clearInterval(this.pingTimer);
    this.dropWaiters();
    socket?.close();
    if (this.listeners.size) this.open();
  }

  /** Connects for a moment if needed and resolves once states have loaded, or after the timeout. */
  waitUntilReady(timeoutMs: number) {
    if (this.fresh()) return Promise.resolve(true);
    return new Promise<boolean>(resolve => {
      const done = (value: boolean) => {
        clearTimeout(timer);
        stop();
        resolve(value);
      };
      const stop = this.subscribe(() => this.ready && done(true));
      const timer = setTimeout(() => done(this.ready), timeoutMs);
    });
  }

  subscribe(listener: () => void) {
    clearTimeout(this.idleTimer);
    this.listeners.add(listener);
    if (!this.socket) this.open();
    else this.fresh();
    return () => {
      this.listeners.delete(listener);
      if (this.listeners.size === 0) this.idleTimer = setTimeout(() => this.close(), IDLE_CLOSE_MS);
    };
  }

  /**
   * Runs a command on the live connection, opening it if needed. With `onEvent`, the command is a subscription:
   * events keep arriving until `close`, and the connection stays open until then.
   */
  async request<T>(message: Record<string, unknown>, onEvent?: (event: unknown) => void): Promise<LiveRequest<T>> {
    const release = this.subscribe(() => {});
    if (!(await this.waitUntilReady(COMMAND_TIMEOUT_MS))) {
      release();
      throw new IntegrationError(this.error ?? "Home Assistant did not answer.");
    }
    const socket = this.socket;
    let id = 0;
    let result: Result;
    try {
      result = await new Promise<Result>((resolve, reject) => {
        const timer = setTimeout(() => {
          this.waiting.delete(id);
          reject(new IntegrationError("Home Assistant took too long to answer."));
        }, COMMAND_TIMEOUT_MS);
        id = this.send(message);
        this.waiting.set(id, { result: answer => { clearTimeout(timer); resolve(answer); }, event: onEvent });
      });
      if (!result.success) throw new HomeAssistantCommandError(result.error?.message ?? "Home Assistant refused the request.", result.error?.code);
    } catch (error) {
      this.waiting.delete(id);
      release();
      throw error;
    }
    if (!onEvent) {
      this.waiting.delete(id);
      release();
    }
    let closed = !onEvent;
    return {
      result: result.result as T,
      close: () => {
        if (closed) return;
        closed = true;
        this.waiting.delete(id);
        if (this.socket === socket && socket?.readyState === WebSocket.OPEN) this.send({ type: "unsubscribe_events", subscription: id });
        release();
      },
    };
  }

  /**
   * Sends a command that answers only once it finishes, such as a script with a delay, and returns once Home
   * Assistant has had `settleMs` to refuse it. Home Assistant keeps running it after this connection closes.
   */
  async start(message: Record<string, unknown>, settleMs = 1500) {
    const release = this.subscribe(() => {});
    try {
      if (!(await this.waitUntilReady(COMMAND_TIMEOUT_MS))) throw new IntegrationError(this.error ?? "Home Assistant did not answer.");
      const refused = await new Promise<Result | null>(resolve => {
        const id = this.send(message);
        const timer = setTimeout(() => { this.waiting.delete(id); resolve(null); }, settleMs);
        this.waiting.set(id, { result: answer => { clearTimeout(timer); this.waiting.delete(id); resolve(answer.success ? null : answer); } });
      });
      if (refused) throw new HomeAssistantCommandError(refused.error?.message ?? "Home Assistant refused the request.", refused.error?.code);
    } finally {
      release();
    }
  }

  /** Loads every state again on the open connection, so a person asking for the home sees Home Assistant's own, whatever the mirror missed. */
  async reload() {
    if (!this.fresh()) return;
    const { result } = await this.request<HassState[]>({ type: "get_states" });
    this.states.clear();
    for (const state of result) {
      this.states.set(state.entity_id, state);
      this.remember(state);
    }
    this.notify();
  }

  private notify() {
    for (const listener of this.listeners) listener();
  }

  private send(message: Record<string, unknown>) {
    const id = ++this.sequence;
    this.socket?.send(JSON.stringify({ id, ...message }));
    return id;
  }

  private open() {
    clearTimeout(this.retryTimer);
    let socket: WebSocket;
    try {
      socket = new WebSocket(webSocketUrl(this.baseUrl));
    } catch {
      this.error = "Invalid Home Assistant address.";
      return;
    }
    this.socket = socket;
    const pending = new Map<number, "states" | "config" | "subscribe" | "entities" | "devices">();
    const loadRegistries = () => {
      pending.set(this.send({ type: "config/entity_registry/list" }), "entities");
      pending.set(this.send({ type: "config/device_registry/list" }), "devices");
    };

    socket.addEventListener("message", event => {
      if (this.socket !== socket) return;
      this.heardAt = Date.now();
      const message = JSON.parse(String(event.data)) as Message;
      switch (message.type) {
        case "auth_required":
          void (typeof this.token === "string" ? Promise.resolve(this.token) : this.token()).then(
            token => { if (this.socket === socket) socket.send(JSON.stringify({ type: "auth", access_token: token })); },
            (error: unknown) => { this.error = error instanceof Error ? error.message : "Could not sign in to Home Assistant."; socket.close(); },
          );
          return;
        case "auth_invalid":
          this.error = "Home Assistant rejected the access token.";
          this.listeners.clear();
          socket.close();
          return;
        case "auth_ok":
          clearInterval(this.pingTimer);
          this.pingTimer = setInterval(() => {
            if (this.socket !== socket) return;
            if (Date.now() - this.heardAt >= STALE_MS) this.reopen();
            else this.send({ type: "ping" });
          }, PING_MS);
          pending.set(this.send({ type: "get_config" }), "config");
          loadRegistries();
          for (const type of ["state_changed", "entity_registry_updated", "device_registry_updated"]) pending.set(this.send({ type: "subscribe_events", event_type: type }), "subscribe");
          pending.set(this.send({ type: "get_states" }), "states");
          return;
        case "result": {
          const waiter = this.waiting.get(message.id);
          if (waiter) {
            waiter.result(message);
            return;
          }
          const kind = pending.get(message.id);
          pending.delete(message.id);
          if (!message.success) return;
          if (kind === "entities") {
            this.auxiliary.clear();
            this.platforms.clear();
            this.entries.clear();
            for (const entry of message.result as EntityEntry[]) {
              this.entries.set(entry.entity_id, entry);
              if (entry.entity_category || entry.hidden_by) this.auxiliary.add(entry.entity_id);
              if (entry.platform) this.platforms.set(entry.entity_id, entry.platform);
            }
          }
          if (kind === "devices") {
            this.devices.clear();
            for (const device of message.result as DeviceEntry[]) this.devices.set(device.id, device);
          }
          if (kind === "config") this.unit = (message.result as { unit_system?: { temperature?: string } })?.unit_system?.temperature === "°F" ? "F" : "C";
          if (kind === "states") {
            this.states.clear();
            for (const state of message.result as HassState[]) {
              this.states.set(state.entity_id, state);
              this.remember(state);
            }
            this.ready = true;
            this.error = null;
            this.retryMs = RECONNECT_MIN_MS;
            this.notify();
          }
          return;
        }
        case "event": {
          const waiter = this.waiting.get(message.id);
          if (waiter?.event) {
            waiter.event(message.event);
            return;
          }
          const { event_type, data: { entity_id, new_state } } = message.event as StateChanged;
          if (event_type !== "state_changed") {
            clearTimeout(this.registryTimer);
            this.registryTimer = setTimeout(() => this.socket === socket && loadRegistries(), REGISTRY_SETTLE_MS);
            return;
          }
          if (new_state) {
            this.states.set(entity_id, new_state);
            this.remember(new_state);
          } else {
            this.states.delete(entity_id);
            this.lastReal.delete(entity_id);
          }
          if (this.ready && WATCHED.has(entity_id.split(".")[0])) this.notify();
          return;
        }
      }
    });

    socket.addEventListener("close", () => {
      if (this.socket !== socket) return;
      this.socket = null;
      this.ready = false;
      clearInterval(this.pingTimer);
      this.dropWaiters();
      if (this.listeners.size === 0) return;
      this.retryTimer = setTimeout(() => this.open(), this.retryMs);
      this.retryMs = Math.min(this.retryMs * 2, RECONNECT_MAX_MS);
    });
    socket.addEventListener("error", () => socket.close());
  }

  private dropWaiters() {
    const waiters = [...this.waiting.values()];
    this.waiting.clear();
    for (const waiter of waiters) {
      waiter.result({ type: "result", id: 0, success: false, error: { code: "disconnected", message: "Lost the connection to Home Assistant." } });
      waiter.event?.({ type: "error", code: "disconnected", message: "Lost the connection to Home Assistant." });
    }
  }

  close() {
    clearTimeout(this.retryTimer);
    clearTimeout(this.registryTimer);
    clearTimeout(this.idleTimer);
    clearInterval(this.pingTimer);
    const socket = this.socket;
    this.socket = null;
    this.ready = false;
    this.dropWaiters();
    socket?.close();
  }
}

const registry = globalThis as unknown as { hearthHassLive?: Map<string, HomeAssistantLive> };
const clients: Map<string, HomeAssistantLive> = registry.hearthHassLive ??= new Map();

export function homeAssistantLive(baseUrl: string, token: () => Promise<string>, integrationId: string): HomeAssistantLive {
  let client = clients.get(integrationId);
  if (!client) clients.set(integrationId, client = new HomeAssistantLive(baseUrl, token));
  return client;
}
