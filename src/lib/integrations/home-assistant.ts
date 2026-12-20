import {
  clamp, deviceId, fanRest, fanTimeable, type ThermostatDevice, type BinarySensorClass, type CoverClass, type CoverState, type Device, type DeviceCommand, type EventClass, type Press, type LockState, type SceneVariant, type SensorClass, type TemperatureUnit, type ThermostatAction, type ThermostatMode, type MediaPlayerDevice, type MediaState, type RepeatMode, parseDeviceId, type AlarmState, type ArmMode, type TodoItem, type VacuumState,
} from "@/lib/devices/types";
import { tailscaleIp, type NetworkAdapter } from "@/lib/away-address";
import { ASSISTANT_TYPES, assistantLibrary, assistantSearch } from "@/lib/music/assistant";
import { homeAssistantToken, type HomeAssistantAccess } from "./home-assistant-auth";
import { HomeAssistantCommandError, hardwareOf, homeAssistantLive, type DeviceEntry, type EntityEntry, type HomeAssistantLive } from "./home-assistant-live";
import { unreachableMessage } from "./reach";
import { spotcastCall, wakeMethodOf } from "./spotcast";
import { HlsUnsupportedError, IntegrationError, SpeakerAsleepError, WebRtcUnsupportedError, countBy, type DeviceHardware, type DeviceList, type HistoryPoint, type IceCandidate, type LogbookEntry, type IceServer, type MediaItem, type Provider, type SpotifyStart, type SpotifyWoken, type WebRtcAnswer } from "./types";

export interface HassState {
  entity_id: string;
  state: string;
  attributes: Record<string, unknown>;
  last_changed?: string;
}

interface HassConfig {
  unit_system?: { temperature?: string };
}

type HassWebRtcEvent =
  | { type: "session"; session_id: string }
  | { type: "answer"; answer: string }
  | { type: "candidate"; candidate: IceCandidate }
  | { type: "error"; code?: string; message?: string };

const WEBRTC_ANSWER_MS = 10_000;
const WEBRTC_GATHER_MS = 1500;
const WEBRTC_QUIET_MS = 250;
/** Home Assistant tries the stream before it answers a Generic Camera step, and gives up on a bad one after about ten seconds. */
const FLOW_TIMEOUT_MS = 45_000;
const sleep = (ms: number) => new Promise(resolve => setTimeout(resolve, ms));

const FAN_SET_SPEED = 1;
const COLOR_MODES = new Set(["hs", "xy", "rgb", "rgbw", "rgbww"]);
const COVER = { open: 1, close: 2, setPosition: 4, stop: 8 };

const HVAC_TO_MODE: Record<string, ThermostatMode> = { off: "off", heat: "heat", cool: "cool", heat_cool: "auto", auto: "auto", dry: "dry", fan_only: "fan" };
const ACTIONS: Record<string, ThermostatAction> = { heating: "heating", preheating: "heating", cooling: "cooling", drying: "drying", fan: "fan", idle: "idle", off: "off" };
const LOCK_STATES: Record<string, LockState> = { locked: "locked", unlocked: "unlocked", locking: "locking", unlocking: "unlocking", jammed: "jammed", open: "open", opening: "unlocking" };
const COVER_CLASSES: Record<string, CoverClass> = { garage: "garage", door: "door", gate: "gate", blind: "blind", shutter: "blind", awning: "blind", shade: "shade", curtain: "curtain", window: "window" };
const COVER_STATES: Record<string, CoverState> = { open: "open", closed: "closed", opening: "opening", closing: "closing", stopped: "stopped" };
const BINARY_CLASSES: Record<string, BinarySensorClass> = {
  door: "door", window: "window", garage_door: "garage", opening: "opening", motion: "motion", occupancy: "occupancy", presence: "occupancy",
  moisture: "leak", smoke: "smoke", gas: "smoke", carbon_monoxide: "smoke",
};
const SENSOR_CLASSES: Record<string, SensorClass> = {
  temperature: "temperature", humidity: "humidity", battery: "battery", illuminance: "illuminance", power: "power", energy: "energy",
  carbon_dioxide: "co2", pm25: "pm25",
};
const EVENT_CLASSES: Record<string, EventClass> = { doorbell: "doorbell", button: "button", motion: "motion" };
const NOT_A_PRESS = /release|initial_press|ongoing|complete|triple|quadruple|multi_press_[3-9]/;

/**
 * How an event entity's `event_type` pressed the button. Integrations name them differently: ZHA and Zigbee2MQTT
 * ("single", "double", "hold"), HomeKit ("single_press", "long_press"), Matter ("multi_press_2", "long_release"),
 * Hue ("short_release", "double_short_release"). The start or end of a press is not a press of its own, except a
 * short release on a button that does not count its presses.
 */
export function pressOf(type: string, types: string[]): Press | null {
  if (/double|multi_press_2$/.test(type)) return "double";
  if (type === "short_release" && !types.includes("multi_press_1")) return "single";
  if (NOT_A_PRESS.test(type)) return null;
  return /long|hold/.test(type) ? "long" : "single";
}

/** Fired before a fan timer starts or stops, so a timer Hearth started earlier ends without turning the fan back. */
const FAN_TIMER_EVENT = "hearth_fan_timer";
/** A month of a thermostat's attribute changes is a large answer over a remote connection. */
const HISTORY_TIMEOUT_MS = 20_000;

/**
 * A thermostat's fan timer and when it ends. Google Nest times its fan itself and reports the end on its own sensor;
 * any other fan with an on mode is timed by a Home Assistant script, whose end Hearth keeps itself (`withFanTimers`).
 */
export function withFanTimer(device: ThermostatDevice, entityId: string, states: Map<string, HassState>, platform: string | undefined, now = Date.now()): ThermostatDevice {
  if (!fanTimeable(device.fanModes)) return device;
  const nest = states.get(`sensor.${entityId.split(".")[1]}_fan_timer_timeout`);
  const ends = nest?.state && Date.parse(nest.state) > now ? nest.state : null;
  return { ...device, fanTimer: platform === "nest" || nest ? "native" : "scripted", fanUntil: device.fanMode === "on" && ends ? new Date(Date.parse(ends)).toISOString() : null };
}

const SCENE_DOMAINS: Record<string, SceneVariant> = { scene: "scene", script: "script", button: "button", input_button: "button" };

/** Areas are not in the REST state objects; a template renders `entity_id<TAB>area` for every entity in one request. */
const AREA_TEMPLATE = "{% for s in states %}{{ s.entity_id }}\t{{ area_name(s.entity_id) or '' }}\n{% endfor %}";

export function parseAreas(rendered: string) {
  const areas = new Map<string, string>();
  for (const line of rendered.split("\n")) {
    const [entityId, area] = line.split("\t");
    if (entityId && area?.trim()) areas.set(entityId.trim(), area.trim());
  }
  return areas;
}

const num = (value: unknown) => typeof value === "number" && Number.isFinite(value) ? value : null;
const str = (value: unknown) => typeof value === "string" ? value : null;
const timestamp = (value: string) => Number.isNaN(Date.parse(value)) ? null : value;

/** `light.living_room_lamp` as "Living room lamp", for an entity Home Assistant gives no name. */
export function humanize(entityId: string) {
  const words = entityId.slice(entityId.indexOf(".") + 1).replace(/_+/g, " ").trim();
  return words ? words[0].toUpperCase() + words.slice(1) : "A device";
}

/** `name` is what Home Assistant's registries call the entity, which outlasts the friendly name an unavailable state can drop. */
export function mapHassState(integrationId: string, entity: HassState, unit: TemperatureUnit, room: string | null = null, name: string | null = null): Device | null {
  const domain = entity.entity_id.split(".")[0];
  const { attributes } = entity;
  const deviceClass = str(attributes.device_class);
  const named = name || str(attributes.friendly_name);
  const base = {
    id: deviceId(integrationId, entity.entity_id),
    integrationId,
    name: named || humanize(entity.entity_id),
    ...(named ? {} : { nameGuessed: true }),
    room,
    available: entity.state !== "unavailable",
    ...(entity.last_changed ? { changedAt: entity.last_changed } : {}),
    ...(num(attributes.battery_level) !== null ? { battery: num(attributes.battery_level) } : {}),
  };
  const on = entity.state === "on";
  const features = num(attributes.supported_features) ?? 0;

  switch (domain) {
    case "light": {
      const colorModes = Array.isArray(attributes.supported_color_modes) ? attributes.supported_color_modes : [];
      const dimmable = colorModes.some(mode => mode !== "onoff");
      const brightness = num(attributes.brightness);
      const supportsColor = colorModes.some(mode => COLOR_MODES.has(mode));
      const hs = Array.isArray(attributes.hs_color) ? attributes.hs_color : null;
      const min = num(attributes.min_color_temp_kelvin), max = num(attributes.max_color_temp_kelvin);
      const temperatureRange = colorModes.includes("color_temp") && min !== null && max !== null ? { min, max } : null;
      const mode = str(attributes.color_mode);
      return {
        ...base, kind: "light", on, dimmable, brightness: on && brightness !== null ? Math.round(brightness / 255 * 100) : 0,
        supportsColor,
        color: supportsColor && hs && num(hs[0]) !== null && num(hs[1]) !== null ? { hue: Math.round(hs[0]), saturation: Math.round(hs[1]) } : null,
        colorMode: mode === "color_temp" ? "white" : mode && COLOR_MODES.has(mode) ? "color" : null,
        temperatureRange,
        temperature: temperatureRange ? num(attributes.color_temp_kelvin) : null,
      };
    }
    case "switch":
    case "input_boolean":
      return { ...base, kind: "switch", on };
    case "fan":
      return { ...base, kind: "fan", on, adjustable: (features & FAN_SET_SPEED) !== 0, speed: on ? num(attributes.percentage) ?? 100 : 0 };
    case "climate": {
      const hvacModes = Array.isArray(attributes.hvac_modes) ? attributes.hvac_modes.map(String) : [];
      const modes = [...new Set(hvacModes.map(mode => HVAC_TO_MODE[mode]).filter(Boolean))];
      const low = num(attributes.target_temp_low), high = num(attributes.target_temp_high);
      const step = num(attributes.target_temp_step) ?? (unit === "F" ? 1 : 0.5);
      const target = num(attributes.temperature) ?? (low !== null && high !== null ? roundTo((low + high) / 2, step) : null);
      return {
        ...base,
        kind: "thermostat",
        unit,
        current: num(attributes.current_temperature),
        target,
        min: num(attributes.min_temp) ?? (unit === "F" ? 45 : 7),
        max: num(attributes.max_temp) ?? (unit === "F" ? 95 : 35),
        step,
        mode: HVAC_TO_MODE[entity.state] ?? "off",
        modes: modes.length ? modes : ["off", "heat"],
        action: typeof attributes.hvac_action === "string" ? ACTIONS[attributes.hvac_action] ?? "idle" : null,
        humidity: num(attributes.current_humidity),
        preset: str(attributes.preset_mode), presets: strings(attributes.preset_modes),
        fanMode: str(attributes.fan_mode), fanModes: strings(attributes.fan_modes),
      };
    }
    case "lock":
      return { ...base, kind: "lock", state: LOCK_STATES[entity.state] ?? "unknown" };
    case "cover":
      return {
        ...base,
        kind: "cover",
        coverClass: COVER_CLASSES[deviceClass ?? ""] ?? "other",
        state: COVER_STATES[entity.state] ?? "unknown",
        position: num(attributes.current_position),
        canStop: (features & COVER.stop) !== 0,
        canSetPosition: (features & COVER.setPosition) !== 0,
      };
    case "binary_sensor":
      return { ...base, kind: "binary_sensor", sensorClass: BINARY_CLASSES[deviceClass ?? ""] ?? "other", active: on };
    case "sensor": {
      const sensorClass = SENSOR_CLASSES[deviceClass ?? ""];
      if (!sensorClass) return null;
      const value = Number.parseFloat(entity.state);
      return { ...base, kind: "sensor", sensorClass, value: Number.isFinite(value) ? value : null, unit: str(attributes.unit_of_measurement) };
    }
    case "camera":
      return { ...base, kind: "camera", streamable: true };
    case "media_player":
      return mapMediaPlayer(base, entity, features);
    case "person": {
      const picture = str(attributes.entity_picture);
      const home = entity.state === "home";
      return {
        ...base, kind: "person", available: entity.state !== "unavailable", home,
        place: home || entity.state === "not_home" || entity.state === "unknown" ? null : entity.state,
        picture: picture ? `/api/devices/${encodeURIComponent(base.id)}/artwork?v=${artworkKey(picture)}` : null,
        since: entity.last_changed ?? null, battery: null,
      };
    }
    case "vacuum": {
      const has = (bit: number) => (features & bit) === bit;
      const state = VACUUM_STATES[entity.state] ?? "idle";
      return {
        ...base, kind: "vacuum", state, battery: num(attributes.battery_level),
        fanSpeed: str(attributes.fan_speed), fanSpeeds: has(VACUUM.fanSpeed) ? strings(attributes.fan_speed_list) : [],
        can: { start: has(VACUUM.start), pause: has(VACUUM.pause), stop: has(VACUUM.stop), dock: has(VACUUM.dock), locate: has(VACUUM.locate), spot: has(VACUUM.spot), areas: has(VACUUM.areas) },
      };
    }
    case "alarm_control_panel": {
      const modes = (Object.entries(ALARM_MODES) as [ArmMode, number][]).filter(([, bit]) => (features & bit) === bit).map(([mode]) => mode);
      const format = str(attributes.code_format);
      return {
        ...base, kind: "alarm", state: ALARM_STATES[entity.state] ?? "disarmed", modes: modes.length ? modes : ["home", "away"],
        codeFormat: format === "number" ? "number" : format === "text" ? "text" : null, codeToArm: attributes.code_arm_required === true && format !== null,
      };
    }
    case "todo": {
      const open = Number.parseInt(entity.state, 10);
      return { ...base, kind: "todo", open: Number.isFinite(open) ? open : 0, can: { add: (features & 1) === 1, remove: (features & 2) === 2, check: (features & 4) === 4 } };
    }
    case "event": {
      const types = strings(attributes.event_types);
      const presses = [...new Set(types.map(type => pressOf(type, types)).filter(press => press != null))];
      return {
        ...base, kind: "event", eventClass: EVENT_CLASSES[deviceClass ?? ""] ?? "other", last: timestamp(entity.state),
        ...typeof attributes.event_type === "string" && { press: pressOf(attributes.event_type, types) }, ...presses.length > 0 && { presses },
      };
    }
    default: {
      const variant = SCENE_DOMAINS[domain];
      return variant ? { ...base, kind: "scene", variant, available: true } : null;
    }
  }
}

/** Home Assistant's `MediaPlayerEntityFeature` bits that Hearth uses. */
const MEDIA = { pause: 1, seek: 2, volume: 4, mute: 8, previous: 16, next: 32, play: 512, output: 2048, shuffle: 32_768, browse: 131_072, repeat: 262_144, group: 524_288, enqueue: 2_097_152, search: 4_194_304 } as const;
const REPEAT: Record<string, RepeatMode> = { off: "off", all: "all", one: "one" };
const MEDIA_STATES: Record<string, MediaState> = { playing: "playing", buffering: "playing", paused: "paused", on: "idle", idle: "idle", standby: "idle", off: "off" };

/** A short key for a cover picture, so its address changes with the track and the browser can cache it. */
export function artworkKey(picture: string) {
  const cache = picture.match(/[?&]cache=([^&]+)/)?.[1];
  if (cache) return cache;
  let hash = 0;
  for (const char of picture) hash = (hash * 31 + char.charCodeAt(0)) | 0;
  return (hash >>> 0).toString(36);
}

function mapMediaPlayer(base: Pick<MediaPlayerDevice, "id" | "integrationId" | "name" | "room" | "available">, entity: HassState, features: number): MediaPlayerDevice {
  const { attributes } = entity;
  const picture = str(attributes.entity_picture);
  const outputs = Array.isArray(attributes.source_list) ? attributes.source_list.filter((item): item is string => typeof item === "string") : [];
  const level = num(attributes.volume_level);
  const has = (bit: number) => (features & bit) === bit;
  const members = Array.isArray(attributes.group_members) ? attributes.group_members.filter((item): item is string => typeof item === "string") : [];
  const contentId = str(attributes.media_content_id), contentType = str(attributes.media_content_type);
  return {
    ...base,
    kind: "media_player",
    state: MEDIA_STATES[entity.state] ?? "idle",
    title: str(attributes.media_title),
    artist: str(attributes.media_artist) ?? str(attributes.media_album_name) ?? str(attributes.app_name),
    album: str(attributes.media_artist) ? str(attributes.media_album_name) : null,
    artwork: picture ? `/api/devices/${encodeURIComponent(base.id)}/artwork?v=${artworkKey(picture)}` : null,
    position: num(attributes.media_position),
    positionAt: str(attributes.media_position_updated_at),
    duration: num(attributes.media_duration),
    volume: level === null ? null : Math.round(level * 100),
    muted: typeof attributes.is_volume_muted === "boolean" ? attributes.is_volume_muted : null,
    outputs,
    output: str(attributes.source),
    shuffle: typeof attributes.shuffle === "boolean" ? attributes.shuffle : null,
    repeat: REPEAT[str(attributes.repeat) ?? ""] ?? null,
    group: members.length > 1 ? members.map(member => deviceId(base.integrationId, member)) : [],
    media: contentId && contentType ? { id: contentId, type: contentType } : null,
    can: {
      pause: has(MEDIA.pause), seek: has(MEDIA.seek), next: has(MEDIA.next), previous: has(MEDIA.previous), volume: has(MEDIA.volume) && level !== null,
      output: has(MEDIA.output) && outputs.length > 0, shuffle: has(MEDIA.shuffle), repeat: has(MEDIA.repeat), group: has(MEDIA.group), play: has(MEDIA.play),
      queue: "mass_player_type" in attributes,
      mute: has(MEDIA.mute), browse: has(MEDIA.browse), search: has(MEDIA.search),
    },
  };
}

const TURN_ON = 128;
/** Each Home Assistant's actions and Google Cast media players, by its address, for waking speakers into Spotify Connect. */
const wakeByServer = new Map<string, { at: number; actions: Set<string>; cast: Set<string> | null }>();
const WAKE_CALL_MS = 30_000;
/** How long a forced poll of an unavailable entity may take before the command is given up. */
const REACH_MS = 15_000;
/** What a pull to refresh reads from the devices themselves, and how long it waits for them. */
const REREAD = new Set(["cover", "lock"]);
const REREAD_MS = 4000;
/** When an unavailable entity is checked again after the poll, as gaps in milliseconds before each check. */
const REACH_CHECKS_MS = [0, 750, 1000, 1250];
/** Lists the Google Cast integration's media players, which the REST API cannot otherwise tell apart before the live socket opens. */
const CAST_TEMPLATE = "{{ integration_entities('cast') | select('match', 'media_player[.]') | list | tojson }}";

const VACUUM = { pause: 4, stop: 8, dock: 16, fanSpeed: 32, locate: 512, spot: 1024, start: 8192, areas: 16384 } as const;
/**
 * A media player's integration. The entity registry says, but it is read over the live socket, which a cold server has
 * not opened yet; Spotify's own entity is then known by the id and name Home Assistant gives it.
 */
export function mediaPlatform(state: HassState, registered?: string) {
  if (registered) return registered;
  if (/^media_player\.spotify(_|$)/.test(state.entity_id) || /^spotify\b/i.test(str(state.attributes.friendly_name) ?? "")) return "spotify";
}

const strings = (value: unknown) => Array.isArray(value) ? value.map(String).filter(Boolean) : [];
const VACUUM_STATES: Record<string, VacuumState> = { cleaning: "cleaning", docked: "docked", returning: "returning", paused: "paused", idle: "idle", error: "error" };
const ALARM_MODES: Record<ArmMode, number> = { home: 1, away: 2, night: 4, vacation: 32 };
const ALARM_STATES: Record<string, AlarmState> = {
  disarmed: "disarmed", armed_home: "armed_home", armed_away: "armed_away", armed_night: "armed_night", armed_vacation: "armed_vacation",
  armed_custom_bypass: "armed_home", arming: "arming", pending: "pending", triggered: "triggered", disarming: "disarming",
};

function roundTo(value: number, step: number) {
  return Math.round(value / step) * step;
}

export interface PlayedTrack {
  title: string;
  artist: string | null;
  media: { id: string; type: string } | null;
}

export interface MediaQueue {
  recent: PlayedTrack[];
  next: PlayedTrack | null;
}

/** Each track a player moved through, newest first, without repeats or the one playing now. */
export function recentTracks(states: HassState[], current: string | null, limit = 8): PlayedTrack[] {
  const seen = new Set(current ? [current] : []);
  const tracks: PlayedTrack[] = [];
  for (const state of [...states].reverse()) {
    const title = str(state.attributes.media_title);
    if (!title || seen.has(title)) continue;
    seen.add(title);
    const id = str(state.attributes.media_content_id), type = str(state.attributes.media_content_type);
    tracks.push({ title, artist: str(state.attributes.media_artist), media: id && type ? { id, type } : null });
    if (tracks.length === limit) break;
  }
  return tracks;
}

function queuedTrack(item: Record<string, unknown> | null): PlayedTrack | null {
  if (!item) return null;
  const media = (item.media_item ?? {}) as Record<string, unknown>;
  const title = str(media.name) ?? str(item.name);
  if (!title) return null;
  const artists = Array.isArray(media.artists) ? media.artists as Record<string, unknown>[] : [];
  const uri = str(media.uri);
  return { title, artist: artists.length ? str(artists[0].name) : null, media: uri ? { id: uri, type: "music" } : null };
}

interface HassBrowse {
  title?: string;
  media_class?: string;
  media_content_id?: string;
  media_content_type?: string;
  can_play?: boolean;
  can_expand?: boolean;
  thumbnail?: string | null;
  children?: HassBrowse[];
}

const MEDIA_KINDS: Record<string, MediaItem["kind"]> = { track: "track", music: "track", album: "album", artist: "artist", playlist: "playlist" };

/** Only covers on the open web are kept, since Home Assistant's own proxied ones need its token. */
function mediaItem(item: HassBrowse): MediaItem[] {
  const title = str(item.title), id = str(item.media_content_id), type = str(item.media_content_type);
  if (!title || !id || !type) return [];
  const thumbnail = str(item.thumbnail);
  return [{
    title, subtitle: null, kind: MEDIA_KINDS[item.media_class ?? ""] ?? "other", media: { id, type },
    artwork: thumbnail && /^https:\/\//i.test(thumbnail) ? thumbnail : null, playable: item.can_play === true, expandable: item.can_expand === true,
  }];
}

export interface TrackedPackage {
  tracking: string;
  status: string;
  info: string;
  location: string;
  at: string | null;
}

interface HassFlowStep {
  type: "form" | "create_entry" | "abort";
  flow_id: string;
  step_id?: string;
  data_schema?: { name?: string }[];
  errors?: Record<string, string> | null;
  reason?: string;
  result?: string | { entry_id?: string };
}

/** Home Assistant's Generic Camera errors, in words. Its stream check reports a wrong password as a timeout. */
const GENERIC_ERRORS: Record<string, string> = {
  timeout: "Home Assistant could not open the stream. Check the address, username, and password, and that Home Assistant can reach the camera.",
  stream_no_route_to_host: "Home Assistant cannot reach that address. Check the camera's IP address and port.",
  stream_unauthorised: "The camera refused the username or password.",
  stream_not_permitted: "The camera refused the username or password.",
  stream_io_error: "The camera closed the stream. Check the stream path, such as /stream1.",
  stream_not_set_up: "Home Assistant's stream integration is not set up.",
  malformed_url: "That is not a valid camera address.",
  relative_url: "Enter the full address, starting with rtsp://.",
  no_still_image_or_stream_url: "Enter the camera's RTSP address.",
};

export interface HassLogbookRow {
  when: string | number;
  name?: string;
  message?: string;
  state?: string;
  entity_id?: string;
  domain?: string;
  context_user_id?: string;
  context_domain?: string;
  context_name?: string;
  context_event_type?: string;
}

interface HassUser {
  id: string;
  name?: string | null;
  system_generated?: boolean;
}

/** Things someone switches by hand; a change to one with no context behind it came from the device itself. */
const HANDS_ON = new Set(["light", "switch", "fan", "lock", "cover", "climate", "input_boolean"]);

const PEOPLE_TEMPLATE = "{% for person in states.person %}{{ person.attributes.user_id }}|{{ person.name }}\n{% endfor %}";

/**
 * Logbook rows as entries, crediting the automation or script that made a change, or the person whose Home Assistant
 * user did, and saying where it was made: HomeKit Bridge acting for Apple Home, or Home Assistant. A change made by a
 * user in `system`, such as the Supervisor that Hearth and other add-ons speak through, is not credited to anyone.
 */
export function logbookEntries(rows: HassLogbookRow[], people: ReadonlyMap<string, string>, system: ReadonlySet<string> = new Set()): LogbookEntry[] {
  // The state each entity last had while reachable, and which are unreachable now, so a return reads as one.
  const settled = new Map<string, string>();
  const away = new Set<string>();
  return rows.flatMap((row): LogbookEntry[] => {
    const at = typeof row.when === "number" ? new Date(row.when * 1000) : new Date(row.when);
    let what = logbookWords(row);
    const name = row.name ?? (row.entity_id && humanize(row.entity_id));
    if (row.entity_id && row.state) {
      const before = settled.get(row.entity_id);
      if (row.state === "unavailable") away.add(row.entity_id);
      else {
        // Back in the state it left in, or in one not known, it only came back; in another, someone changed it meanwhile.
        if (away.delete(row.entity_id) && (before === undefined || before === row.state || row.state === "unknown")) what = "came back online";
        if (row.state !== "unknown") settled.set(row.entity_id, row.state);
      }
    }
    if (Number.isNaN(at.getTime()) || !name || !what) return [];
    if (what === "came back online" || what === "went offline") return [{ at, nativeId: row.entity_id ?? null, name, what, by: null, via: null }];
    const automated = row.context_domain === "automation" || row.context_domain === "script";
    const machine = row.context_user_id !== undefined && system.has(row.context_user_id);
    const homeKit = row.context_domain === "homekit";
    const user = row.context_user_id && !machine ? row.context_user_id : null;
    const by = automated && row.context_name ? `the ${row.context_name} ${row.context_domain}` : user ? people.get(user) ?? null : null;
    const domain = row.entity_id?.split(".")[0] ?? "";
    const inHomeAssistant = !machine && (automated || user !== null || row.context_event_type === "call_service");
    const via = automated || machine || homeKit ? null
      : inHomeAssistant ? "in Home Assistant"
        : HANDS_ON.has(domain) && !row.context_event_type ? "at the device" : null;
    const source = homeKit ? "apple-home" : inHomeAssistant ? "home-assistant" : null;
    return [{ at, nativeId: row.entity_id ?? null, name, what, by, via, source }];
  });
}

const SWITCHED_DOMAINS = new Set(["light", "switch", "fan", "input_boolean"]);
const TRANSITIONS = new Set(["locking", "unlocking", "opening", "closing"]);

/** A bare state, as the live logbook sends it, in the log's words; null for a step on the way, such as "unlocking". */
function stateWords(domain: string, state: string) {
  if (TRANSITIONS.has(state)) return null;
  if (SWITCHED_DOMAINS.has(domain) && (state === "on" || state === "off")) return `turned ${state}`;
  if (state === "unavailable") return "became unavailable";
  return `changed to ${state}`;
}

/** The logbook's message, worded like Hearth's own entries; null for chatter not worth listing. */
function logbookWords(row: HassLogbookRow) {
  const domain = row.entity_id?.split(".")[0] ?? row.domain ?? "";
  const message = (row.message ?? (row.state ? stateWords(domain, row.state) ?? "" : "")).trim().replace(/^(was|is) /, "");
  if (!message) return null;
  if (row.domain === "automation" && message.startsWith("triggered")) return "ran";
  if (row.domain === "script" && message.startsWith("started")) return "ran";
  if (message === "became unavailable") return "went offline";
  const changed = /^changed to (.+)$/.exec(message);
  return changed ? (["locked", "unlocked", "jammed", "open", "opened", "closed", "home", "away"].includes(changed[1]) ? changed[1].replace(/^open$/, "opened").replace(/^away$/, "left home").replace(/^home$/, "came home") : `changed to ${changed[1]}`) : message;
}

export class HomeAssistantProvider implements Provider {
  private readonly base: URL;
  private readonly token: () => Promise<string>;
  private readonly live: HomeAssistantLive;
  /** Reached through the Supervisor's proxy, which wants its token on every request and holds each answer until it ends. */
  private readonly supervisor: boolean;
  private static readonly areaCache = new Map<string, { at: number; areas: Map<string, string> }>();
  private static readonly peopleCache = new Map<string, { at: number; people: Map<string, string>; system: Set<string> }>();
  private static readonly hardwareCache = new Map<string, { at: number; hardware: DeviceHardware[] }>();

  constructor(private readonly integrationId: string, config: HomeAssistantAccess) {
    this.base = new URL(config.url.endsWith("/") ? config.url : `${config.url}/`);
    this.token = homeAssistantToken(config);
    this.supervisor = "supervisor" in config;
    this.live = homeAssistantLive(this.base.toString(), this.token, integrationId);
  }

  subscribe(onChange: () => void) {
    return this.live.subscribe(onChange);
  }

  /**
   * Home Assistant only knows what an integration last reported, and one that polls, or a HomeKit accessory that
   * dozes, can be minutes behind a door moved by hand; `update_entity` makes each read its device now.
   */
  async refresh() {
    const states = this.live.snapshot() ?? await this.request<HassState[]>("api/states");
    const doors = states.map(state => state.entity_id).filter(id => REREAD.has(id.split(".")[0]));
    if (doors.length) await this.call("homeassistant", "update_entity", { entity_id: doors }, REREAD_MS).catch(() => {});
    await this.live.reload();
  }

  /**
   * Who each Home Assistant user is, for crediting changes: the person tied to the user, else the user's own name, and
   * which users are system ones, such as the Supervisor. Kept a few minutes, as areas are.
   */
  private async people() {
    const cached = HomeAssistantProvider.peopleCache.get(this.integrationId);
    if (cached && Date.now() - cached.at < 300_000) return cached;
    const [persons, users] = await Promise.all([
      this.request<string>("api/template", { method: "POST", body: JSON.stringify({ template: PEOPLE_TEMPLATE }) }, "text")
        .then(text => text.split("\n").map(line => line.split("|")).filter(([id, name]) => id && name).map(([id, name]) => [id.trim(), name.trim()] as const), () => []),
      this.live.request<HassUser[]>({ type: "config/auth/list" }).then(answer => answer.result ?? [], () => []),
    ]);
    const people = new Map([...users.filter(user => !user.system_generated && user.name?.trim()).map(user => [user.id, user.name!.trim()] as const), ...persons]);
    const found = { at: Date.now(), people, system: new Set(users.filter(user => user.system_generated).map(user => user.id)) };
    // An answer lost to a dropped connection is asked again next time rather than kept.
    if (persons.length || users.length) HomeAssistantProvider.peopleCache.set(this.integrationId, found);
    return found;
  }

  /** Areas change rarely and cost a template render, so they are cached for a few minutes. */
  private async areas() {
    const cached = HomeAssistantProvider.areaCache.get(this.integrationId);
    if (cached && Date.now() - cached.at < 300_000) return cached.areas;
    const areas = await this.request<string>("api/template", { method: "POST", body: JSON.stringify({ template: AREA_TEMPLATE }) }, "text").then(parseAreas, () => new Map<string, string>());
    HomeAssistantProvider.areaCache.set(this.integrationId, { at: Date.now(), areas });
    return areas;
  }

  /**
   * The open connection's registries when it has them, which follow every change; otherwise both registries asked for
   * once and kept for a few minutes, as hardware rarely changes.
   */
  async hardware() {
    const mirrored = this.live.hardware();
    if (mirrored) return mirrored;
    const cached = HomeAssistantProvider.hardwareCache.get(this.integrationId);
    if (cached && Date.now() - cached.at < 300_000) return cached.hardware;
    const [entities, devices] = await Promise.all([
      this.live.request<EntityEntry[]>({ type: "config/entity_registry/list" }),
      this.live.request<DeviceEntry[]>({ type: "config/device_registry/list" }),
    ]);
    const hardware = hardwareOf(entities.result, devices.result);
    HomeAssistantProvider.hardwareCache.set(this.integrationId, { at: Date.now(), hardware });
    return hardware;
  }

  private async request<T>(path: string, init?: RequestInit, parse: "json" | "text" = "json"): Promise<T> {
    const token = await this.token();
    let response: Response;
    try {
      response = await fetch(new URL(path, this.base), {
        ...init,
        cache: "no-store",
        signal: init?.signal ?? AbortSignal.timeout(8000),
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      });
    } catch {
      throw new IntegrationError(unreachableMessage("Home Assistant", this.base));
    }
    if (response.status === 401) throw new IntegrationError("Home Assistant rejected the access token.");
    if (!response.ok) throw new IntegrationError(`Home Assistant answered with ${response.status} ${response.statusText}.`);
    return (parse === "json" ? response.json() : response.text()) as Promise<T>;
  }

  async check() {
    await this.request("api/");
  }

  /** The Tailscale IPv4 of the machine Home Assistant runs on, from the adapters its Network settings list, or null without one. */
  async tailscaleIp() {
    const answer = await this.live.request<{ adapters: NetworkAdapter[] }>({ type: "network" });
    return tailscaleIp(answer.result.adapters);
  }

  async listDevices() {
    const mirrored = this.live.snapshot();
    const [unit, states, areas] = mirrored
      ? [this.live.unit, mirrored, await this.areas()] as const
      : await Promise.all([
        this.request<HassConfig>("api/config").then((config): TemperatureUnit => config.unit_system?.temperature === "°F" ? "F" : "C"),
        this.request<HassState[]>("api/states"),
        this.areas(),
      ]);
    const shown = states.map(state => this.live.shown(state));
    const devices: Device[] = [];
    const skipped: string[] = [];
    const byId = new Map(shown.map(state => [state.entity_id, state]));
    for (const state of shown) {
      let device = mapHassState(this.integrationId, state, unit, areas.get(state.entity_id) ?? null, this.knownName(state));
      // A person's phone battery lives on the tracker that follows them.
      if (device?.kind === "person") device = { ...device, battery: num(byId.get(str(state.attributes.source) ?? "")?.attributes.battery_level) };
      if (device?.kind === "thermostat") device = withFanTimer(device, state.entity_id, byId, this.live.platforms.get(state.entity_id));
      if (!device) skipped.push(state.entity_id.split(".")[0]);
      else {
        const platform = device.kind === "media_player" ? mediaPlatform(state, this.live.platforms.get(state.entity_id)) : undefined;
        devices.push({ ...device, ...(platform ? { platform } : {}), ...(this.live.auxiliary.has(state.entity_id) ? { auxiliary: true } : {}) } as Device);
      }
    }
    return { devices, unsupported: countBy(skipped) } satisfies DeviceList;
  }

  /**
   * Home Assistant already turns every camera it knows into MJPEG and JPEG, whatever the camera speaks. The Supervisor
   * buffers an answer until it ends, so through it MJPEG, which never ends, is refused rather than held for minutes.
   */
  async camera(entityId: string, mode: "stream" | "snapshot", signal: AbortSignal) {
    if (!entityId.startsWith("camera.")) throw new IntegrationError("That device is not a camera.");
    if (mode === "stream" && this.supervisor) throw new IntegrationError("The Supervisor cannot relay MJPEG from Home Assistant.");
    const token = await this.token();
    try {
      return await fetch(new URL(`api/${mode === "stream" ? "camera_proxy_stream" : "camera_proxy"}/${entityId}`, this.base), {
        headers: { Authorization: `Bearer ${token}` },
        cache: "no-store",
        signal,
      });
    } catch {
      throw new IntegrationError(unreachableMessage("Home Assistant", this.base));
    }
  }

  /**
   * WebRTC the way Home Assistant's own frontend plays cameras: its built-in go2rtc answers the offer, so RTSP
   * cameras stream with sub-second latency instead of being rebuilt as MJPEG from stills. Candidates that arrive
   * shortly after the answer are collected and returned with it.
   */
  async cameraWebRtc(entityId: string, offer: string): Promise<WebRtcAnswer> {
    if (!entityId.startsWith("camera.")) throw new IntegrationError("That device is not a camera.");
    const capabilities = await this.live.request<{ frontend_stream_types?: string[] }>({ type: "camera/capabilities", entity_id: entityId }).catch(() => null);
    if (capabilities && !capabilities.result.frontend_stream_types?.includes("web_rtc")) throw new WebRtcUnsupportedError("This camera does not offer WebRTC in Home Assistant.");

    const candidates: IceCandidate[] = [];
    let lastCandidateAt = 0;
    let late: ((candidate: IceCandidate) => void) | null = null;
    let answered: (sdp: string) => void = () => {};
    let failed: (error: Error) => void = () => {};
    let finish: () => void = () => {};
    const answer = new Promise<string>((resolve, reject) => { answered = resolve; failed = reject; });
    const ended = new Promise<void>(resolve => { finish = resolve; });
    const onEvent = (raw: unknown) => {
      const event = raw as HassWebRtcEvent;
      if (event.type === "answer") answered(event.answer);
      else if (event.type === "candidate") {
        if (late) return late(event.candidate);
        candidates.push(event.candidate);
        lastCandidateAt = Date.now();
      } else if (event.type === "error") {
        failed(new IntegrationError(event.message ?? "Home Assistant could not start the stream."));
        finish();
      }
    };

    let session;
    try {
      session = await this.live.request({ type: "camera/webrtc/offer", entity_id: entityId, offer }, onEvent);
    } catch (error) {
      if (!(error instanceof HomeAssistantCommandError) || error.code !== "unknown_command") throw error;
      const legacy = await this.live.request<{ answer: string }>({ type: "camera/web_rtc_offer", entity_id: entityId, offer });
      return { answer: legacy.result.answer, candidates: [], close: () => {}, onCandidate: () => {}, ended: new Promise<void>(() => {}) };
    }
    try {
      const sdp = await Promise.race([answer, sleep(WEBRTC_ANSWER_MS).then(() => { throw new IntegrationError("The camera did not answer in time."); })]);
      const started = Date.now();
      while (Date.now() - started < WEBRTC_GATHER_MS && !(Date.now() - Math.max(lastCandidateAt, started) > WEBRTC_QUIET_MS && (candidates.length > 0 || sdp.includes("a=candidate")))) await sleep(50);
      return {
        answer: sdp,
        candidates,
        close: () => { session.close(); finish(); },
        onCandidate: listener => { late = listener; },
        ended,
      };
    } catch (error) {
      session.close();
      throw error;
    }
  }

  /**
   * An RTSP camera added as a Generic Camera in Home Assistant, which then streams it through its own go2rtc. Home
   * Assistant tries the stream before it saves, and answers with a timeout for a wrong address and a wrong password
   * alike. Needs an administrator's token.
   */
  async addRtspCamera(source: { url: string; username?: string; password?: string }, name: string) {
    const flow = (path: string, body: Record<string, unknown>) => this.request<HassFlowStep>(path, { method: "POST", body: JSON.stringify(body), signal: AbortSignal.timeout(FLOW_TIMEOUT_MS) }).catch(error => {
      if (error instanceof IntegrationError && /rejected the access token|403/.test(error.message)) throw new IntegrationError("Adding a camera needs a Home Assistant token from an administrator account.");
      throw error;
    });
    let step = await flow("api/config/config_entries/flow", { handler: "generic", show_advanced_options: false });
    const nested = step.data_schema?.some(field => field.name === "advanced");
    const options = { framerate: 2, verify_ssl: false, rtsp_transport: "tcp", authentication: "basic" };
    step = await flow(`api/config/config_entries/flow/${step.flow_id}`, {
      stream_source: source.url,
      ...(source.username ? { username: source.username } : {}),
      ...(source.password ? { password: source.password } : {}),
      ...(nested ? { advanced: options } : options),
    });
    if (step.type === "form" && step.step_id === "user_confirm") step = await flow(`api/config/config_entries/flow/${step.flow_id}`, { confirmed_ok: true });
    if (step.type === "abort") throw new IntegrationError(step.reason === "already_configured" ? "Home Assistant already has this camera." : `Home Assistant stopped: ${step.reason ?? "unknown reason"}.`);
    if (step.type !== "create_entry") throw new IntegrationError(GENERIC_ERRORS[Object.values(step.errors ?? {})[0] ?? ""] ?? "Home Assistant could not add the camera.");
    const entryId = typeof step.result === "string" ? step.result : step.result?.entry_id;
    const template = `{% for entity in integration_entities('generic') %}{% if config_entry_id(entity) == '${entryId}' %}{{ entity }}{% endif %}{% endfor %}`;
    for (let attempt = 0; attempt < 20; attempt++) {
      const entityId = (await this.request<string>("api/template", { method: "POST", body: JSON.stringify({ template }) }, "text").catch(() => "")).trim();
      if (entityId.startsWith("camera.")) {
        await this.live.request({ type: "config/entity_registry/update", entity_id: entityId, name }).catch(() => undefined);
        return entityId;
      }
      await sleep(250);
    }
    throw new IntegrationError("Home Assistant added the camera, but it has not appeared yet. Try Add tile in a moment.");
  }

  /** Whether the camera offers WebRTC, and the STUN and TURN servers Home Assistant hands its own frontend for it. */
  async cameraWebRtcConfig(entityId: string) {
    const [capabilities, config] = await Promise.all([
      this.live.request<{ frontend_stream_types?: string[] }>({ type: "camera/capabilities", entity_id: entityId }).catch(() => null),
      this.live.request<{ configuration?: { iceServers?: IceServer[] } }>({ type: "camera/webrtc/get_client_config", entity_id: entityId }).catch(() => null),
    ]);
    return {
      supported: !capabilities || Boolean(capabilities.result.frontend_stream_types?.includes("web_rtc")),
      iceServers: config?.result.configuration?.iceServers ?? [],
    };
  }

  /**
   * Home Assistant's recorder: sensor states as numbers, and a thermostat's room temperature from its attributes. A
   * room temperature change only touches the climate entity's attributes, so it moves `last_updated` and leaves
   * `last_changed` at the last mode change; each point is stamped with `last_updated` for that reason.
   */
  async history(entityId: string, from: Date, to: Date): Promise<HistoryPoint[] | null> {
    const climate = entityId.startsWith("climate.");
    if (!climate && !entityId.startsWith("sensor.")) return null;
    const params = new URLSearchParams({ filter_entity_id: entityId, end_time: to.toISOString() });
    // Attribute-only changes are not significant, and the attributes are where a thermostat keeps its room temperature.
    if (climate) params.set("significant_changes_only", "0");
    else {
      params.set("minimal_response", "");
      params.set("no_attributes", "");
    }
    const rows = await this.request<{ state: string; last_changed?: string; last_updated?: string; attributes?: Record<string, unknown> }[][]>(
      `api/history/period/${from.toISOString()}?${params}`, { signal: AbortSignal.timeout(HISTORY_TIMEOUT_MS) });
    return (rows[0] ?? []).flatMap(entry => {
      const value = climate ? num(entry.attributes?.current_temperature) : Number.parseFloat(entry.state);
      const t = Date.parse(entry.last_updated ?? entry.last_changed ?? "");
      return value !== null && Number.isFinite(value) && Number.isFinite(t) ? [{ t: Math.max(t, from.getTime()), v: value }] : [];
    });
  }

  /** Home Assistant's logbook, with who did each change: a person from the user behind it, or the automation or script that ran it. */
  async logbook(from: Date, to: Date, nativeIds?: string[]): Promise<LogbookEntry[]> {
    const everything = () => this.request<HassLogbookRow[]>(`api/logbook/${from.toISOString()}?${new URLSearchParams({ end_time: to.toISOString() })}`);
    // Asking about only the devices Hearth shows skips every sensor's chatter, which on a busy home is most of the logbook.
    const rows = nativeIds?.length
      ? this.live.request<HassLogbookRow[]>({ type: "logbook/get_events", start_time: from.toISOString(), end_time: to.toISOString(), entity_ids: nativeIds }).then(answer => answer.result, everything)
      : everything();
    const [found, { people, system }] = await Promise.all([rows, this.people()]);
    return logbookEntries(found, people, system);
  }

  /**
   * HLS through Home Assistant's stream integration: slower to start than WebRTC, but it only needs plain HTTP, which
   * Hearth relays. Home Assistant is always asked, as `camera/capabilities` leaves HLS out for any camera with its own
   * WebRTC, such as the Frigate integration's, which still streams HLS. Only its refusal to stream a camera at all is
   * `HlsUnsupportedError`; a cloud camera that answers with a recording is caught by the players, which want a live playlist.
   */
  async cameraHls(entityId: string) {
    if (!entityId.startsWith("camera.")) throw new IntegrationError("That device is not a camera.");
    const stream = await this.live.request<{ url: string }>({ type: "camera/stream", entity_id: entityId, format: "hls" }).catch(error => {
      const reason = error instanceof Error ? error.message : String(error);
      const refused = /does not support (streaming|play stream)/i.test(reason);
      console.warn(`Home Assistant HLS for ${entityId}: ${refused ? "refused, the app falls back to MJPEG" : "failed to start"}: ${reason}`);
      if (refused) throw new HlsUnsupportedError("Home Assistant does not offer live HLS for this camera.");
      throw new IntegrationError(`Home Assistant could not start a stream: ${reason}`);
    });
    if (!stream.result.url.startsWith("/api/hls/")) throw new IntegrationError("Home Assistant returned an unexpected stream address.");
    return stream.result.url;
  }

  /** The cover of what a media player is playing. Home Assistant proxies it, and remote covers are fetched as they are. */
  async artwork(entityId: string, signal: AbortSignal) {
    if (!entityId.startsWith("media_player.") && !entityId.startsWith("person.")) throw new IntegrationError("That device has no picture.");
    const picture = str((await this.request<HassState>(`api/states/${entityId}`)).attributes.entity_picture);
    if (!picture) throw new IntegrationError("Nothing is playing.");
    const remote = /^https?:\/\//i.test(picture);
    const token = remote ? null : await this.token();
    try {
      return await fetch(remote ? picture : new URL(picture.replace(/^\//, ""), this.base), {
        headers: token ? { Authorization: `Bearer ${token}` } : undefined,
        cache: "no-store",
        signal,
      });
    } catch {
      throw new IntegrationError(unreachableMessage("Home Assistant", this.base));
    }
  }

  /**
   * What played on a media player today, from Home Assistant's history, and what plays next where Music Assistant
   * runs it. The history keeps each track's content id, so a recent track can be played again.
   */
  async mediaQueue(entityId: string, current: string | null, askQueue: boolean): Promise<MediaQueue> {
    if (!entityId.startsWith("media_player.")) throw new IntegrationError("That device is not a media player.");
    const since = new Date(Date.now() - 86_400_000).toISOString();
    const [history, queue] = await Promise.all([
      this.request<HassState[][]>(`api/history/period/${encodeURIComponent(since)}?filter_entity_id=${encodeURIComponent(entityId)}`).catch(() => []),
      askQueue
        ? this.request<{ service_response?: Record<string, { next_item?: Record<string, unknown> | null }> }>("api/services/music_assistant/get_queue?return_response", { method: "POST", body: JSON.stringify({ entity_id: entityId }) }).catch(() => null)
        : Promise.resolve(null),
    ]);
    return { recent: recentTracks(history[0] ?? [], current), next: queuedTrack(queue?.service_response?.[entityId]?.next_item ?? null) };
  }

  /** Searches what the player can play, as Music Assistant and most streaming players can. The action only answers with data, so it needs `return_response`. */
  async searchMedia(entityId: string, query: string): Promise<MediaItem[]> {
    if (!entityId.startsWith("media_player.")) throw new IntegrationError("That device is not a media player.");
    const result = await this.request<{ service_response?: Record<string, { result?: HassBrowse[] }> }>("api/services/media_player/search_media?return_response", {
      method: "POST", body: JSON.stringify({ entity_id: entityId, search_query: query }),
    }).catch(() => { throw new IntegrationError("This player cannot search for music."); });
    return (result.service_response?.[entityId]?.result ?? []).flatMap(mediaItem);
  }

  /** The Music Assistant server behind one of its players, which its library and search actions are asked through. */
  private async assistantEntry(entityId: string) {
    if (!/^media_player\.\w+$/.test(entityId)) throw new IntegrationError("That device is not a media player.");
    const entry = (await this.request<string>("api/template", { method: "POST", body: JSON.stringify({ template: `{{ config_entry_id('${entityId}') or '' }}` }) }, "text").catch(() => "")).trim();
    if (!entry) throw new IntegrationError("Home Assistant did not say which Music Assistant server plays there.");
    return entry;
  }

  private async assistantCall<T>(action: string, entityId: string, data: Record<string, unknown>) {
    const config_entry_id = await this.assistantEntry(entityId);
    const result = await this.request<{ service_response?: T }>(`api/services/music_assistant/${action}?return_response`, { method: "POST", body: JSON.stringify({ config_entry_id, ...data }) })
      .catch((error: unknown) => { throw new IntegrationError(error instanceof IntegrationError ? `Music Assistant did not answer. ${error.message}` : "Music Assistant did not answer."); });
    return result.service_response;
  }

  async assistantLibrary(entityId: string, type: "track" | "artist" | "album" | "playlist") {
    return assistantLibrary(await this.assistantCall<{ items?: unknown }>("get_library", entityId, { media_type: type, limit: 200, order_by: "name" }));
  }

  async assistantSearch(entityId: string, query: string) {
    return assistantSearch(await this.assistantCall<Record<string, unknown>>("search", entityId, { name: query, media_type: ASSISTANT_TYPES, limit: 12 }));
  }

  /** Plays the first address, then queues the rest where the player can; one that cannot queue plays only the first. */
  async playUrls(entityId: string, urls: string[]) {
    if (!/^media_player\.\w+$/.test(entityId)) throw new IntegrationError("That device is not a media player.");
    const [first, ...rest] = urls;
    if (!first) return 0;
    const entity = await this.request<HassState>(`api/states/${entityId}`);
    const queues = ((num(entity.attributes.supported_features) ?? 0) & MEDIA.enqueue) === MEDIA.enqueue;
    await this.call("media_player", "play_media", { entity_id: entityId, media_content_id: first, media_content_type: "music" });
    if (!queues) return 1;
    for (const url of rest) await this.call("media_player", "play_media", { entity_id: entityId, media_content_id: url, media_content_type: "music", enqueue: "add" });
    return urls.length;
  }

  /**
   * Every action this Home Assistant offers, as `domain.action`, and its Google Cast media players, or null when it
   * cannot say. Kept a few minutes: they change when an integration is added.
   */
  private async wakeSetup() {
    const kept = wakeByServer.get(this.base.href);
    if (kept && Date.now() - kept.at < 300_000) return kept;
    const [domains, cast] = await Promise.all([
      this.request<{ domain: string; services: Record<string, unknown> }[]>("api/services"),
      this.request<string>("api/template", { method: "POST", body: JSON.stringify({ template: CAST_TEMPLATE }) }, "text")
        .then(text => new Set(strings(JSON.parse(text))), () => null),
    ]);
    const setup = { at: Date.now(), actions: new Set(domains.flatMap(({ domain, services }) => Object.keys(services).map(service => `${domain}.${service}`))), cast };
    wakeByServer.set(this.base.href, setup);
    return setup;
  }

  async spotifyWake() {
    const { actions, cast } = await this.wakeSetup();
    return { method: wakeMethodOf(actions), cast: [...cast ?? []] };
  }

  /** The Spotcast account signed in as `account`, when Spotcast has more than one; its default account otherwise. */
  private async spotcastAccount(account: string | null) {
    if (!account) return undefined;
    const entries = await this.live.request<{ entry_id: string; title: string }[]>({ type: "config_entries/get", domain: "spotcast" }).then(answer => answer.result, () => []);
    return entries.length > 1 ? entries.find(entry => entry.title === account)?.entry_id : undefined;
  }

  /** What Google calls a Cast speaker: its device's own name, which a rename in Home Assistant leaves alone. */
  private async castName(entityId: string) {
    const template = `{{ device_attr(device_id('${entityId}'), 'name') or '' }}`;
    return (await this.request<string>("api/template", { method: "POST", body: JSON.stringify({ template }) }, "text").catch(() => "")).trim() || null;
  }

  /**
   * Spotify on a speaker Spotify Connect cannot see yet. Spotify lists an idle Google Cast speaker only once something
   * casts Spotify to it, which Spotcast does, or Google Assistant when asked to play Spotify there by the name Google
   * knows it by. Any other speaker that is off is turned on, which brings a Spotify Connect speaker back.
   */
  async startSpotify(entityId: string, { media, shuffle, account }: SpotifyStart): Promise<SpotifyWoken> {
    if (!/^media_player\.\w+$/.test(entityId)) throw new IntegrationError("That device is not a media player.");
    const [entity, setup] = await Promise.all([this.request<HassState>(`api/states/${entityId}`), this.wakeSetup()]);
    const name = this.nameOf(entity);
    const platform = this.live.platforms.get(entityId);
    const cast = platform ? platform === "cast" : setup.cast?.has(entityId) ?? true;
    const method = cast ? wakeMethodOf(setup.actions) : null;
    if (method === "spotcast") {
      const spotcast = spotcastCall(setup.actions, entityId, media, shuffle, await this.spotcastAccount(account));
      if (spotcast) {
        await this.call("spotcast", spotcast.service, spotcast.data, WAKE_CALL_MS).catch((error: unknown) => {
          throw new IntegrationError(`Spotcast could not start Spotify on ${name}${error instanceof IntegrationError ? `: ${error.message}` : "."}`);
        });
        return spotcast.started ? { started: true } : { started: false, names: [name], late: `Spotcast started ${name}, but Spotify did not list it.`, voice: true };
      }
    }
    if (method === "assistant") {
      const spoken = await this.castName(entityId) ?? name;
      await this.call("google_assistant_sdk", "send_text_command", { command: `play Spotify on ${spoken}` }, WAKE_CALL_MS).catch((error: unknown) => {
        throw new IntegrationError(`Google Assistant could not start Spotify on ${name}${error instanceof IntegrationError ? `: ${error.message}` : "."}`);
      });
      return {
        started: false, names: [spoken, name],
        late: `Google Assistant did not start Spotify on ${spoken}.`, voice: true,
      };
    }
    if (cast) throw new SpeakerAsleepError(`Home Assistant has no way to start Spotify on ${name} by itself.`);
    if (entity.state === "off" && (num(entity.attributes.supported_features) ?? 0) & TURN_ON) {
      await this.call("media_player", "turn_on", { entity_id: entityId });
      return { started: false, names: [name], late: `${name} turned on, but Spotify cannot see it. Turn on Spotify Connect on it, or play to it once from the Spotify app.`, voice: false };
    }
    throw new IntegrationError(`Spotify cannot see ${name}. Turn on Spotify Connect on it, or play to it once from the Spotify app.`);
  }

  /** Without an id, the top of the player's library, such as Spotify's playlists, albums, and artists. */
  async browseMedia(entityId: string, media: { id: string; type: string } | null) {
    if (!entityId.startsWith("media_player.")) throw new IntegrationError("That device is not a media player.");
    const answer = await this.live.request<HassBrowse>({ type: "media_player/browse_media", entity_id: entityId, ...(media ? { media_content_id: media.id, media_content_type: media.type } : {}) })
      .catch((error: unknown) => { throw new IntegrationError(error instanceof IntegrationError ? `This player could not open that. Home Assistant said: ${error.message}` : "This player could not open that."); });
    return { title: str(answer.result.title) ?? "", items: (answer.result.children ?? []).flatMap(mediaItem) };
  }

  /**
   * The rooms a vacuum can clean: the Home Assistant areas mapped to its own segments in the vacuum's entity settings,
   * which Home Assistant keeps in the entity registry. A vacuum not mapped yet has none.
   */
  async vacuumAreas(entityId: string) {
    if (!entityId.startsWith("vacuum.")) throw new IntegrationError("That device is not a vacuum.");
    const [entry, areas] = await Promise.all([
      this.live.request<{ options?: { vacuum?: { area_mapping?: Record<string, string[]> } } }>({ type: "config/entity_registry/get", entity_id: entityId }),
      this.live.request<{ area_id: string; name: string }[]>({ type: "config/area_registry/list" }),
    ]).catch(() => { throw new IntegrationError("Home Assistant did not say which rooms the vacuum knows."); });
    const mapped = entry.result.options?.vacuum?.area_mapping ?? {};
    return areas.result.filter(area => mapped[area.area_id]?.length).map(area => ({ id: area.area_id, name: area.name }));
  }

  /** A shopping or to-do list's items. The action only answers with data, so it needs `return_response`. */
  async todoItems(entityId: string): Promise<TodoItem[]> {
    if (!entityId.startsWith("todo.")) throw new IntegrationError("That device is not a list.");
    const result = await this.request<{ service_response?: Record<string, { items?: Record<string, unknown>[] }> }>("api/services/todo/get_items?return_response", { method: "POST", body: JSON.stringify({ entity_id: entityId }) });
    return (result.service_response?.[entityId]?.items ?? []).flatMap(item => {
      const summary = str(item.summary);
      return summary ? [{ uid: str(item.uid) ?? summary, summary, done: item.status === "completed" }] : [];
    });
  }

  /** The first text-to-speech service Home Assistant has, for announcements. */
  private async speechService() {
    const template = "{% set found = states.tts | map(attribute='entity_id') | list %}{{ found[0] if found else '' }}";
    return (await this.request<string>("api/template", { method: "POST", body: JSON.stringify({ template }) }, "text").catch(() => "")).trim() || null;
  }

  /** The 17TRACK integration's config entry, when Home Assistant has one set up. */
  async packageTracker() {
    const template = "{% set found = integration_entities('seventeentrack') %}{{ config_entry_id(found[0]) if found else '' }}";
    const rendered = await this.request<string>("api/template", { method: "POST", body: JSON.stringify({ template }) }, "text").catch(() => "");
    return rendered.trim() || null;
  }

  async trackPackage(entryId: string, tracking: string, name: string) {
    await this.call("seventeentrack", "add_package", { config_entry_id: entryId, package_tracking_number: tracking, package_friendly_name: name });
  }

  /** Every package 17TRACK follows. The action only answers with data, so it needs `return_response`. */
  async trackedPackages(entryId: string): Promise<TrackedPackage[]> {
    const result = await this.request<{ service_response?: { packages?: Record<string, unknown>[] } }>("api/services/seventeentrack/get_packages?return_response", { method: "POST", body: JSON.stringify({ config_entry_id: entryId }) });
    return (result.service_response?.packages ?? []).flatMap(item => {
      const tracking = str(item.tracking_number);
      return tracking ? [{ tracking, status: str(item.status) ?? "", info: str(item.info_text) ?? "", location: str(item.location) ?? "", at: str(item.timestamp) }] : [];
    });
  }

  /** Home Assistant's HLS needs no sign in, but the Supervisor's proxy refuses any request without its token. */
  async cameraHlsFetch(path: string, search: string, signal: AbortSignal) {
    if (!path.startsWith("/api/hls/")) throw new IntegrationError("Not a stream address.");
    const token = await this.token();
    try {
      return await fetch(new URL(`${path.slice(1)}${search}`, this.base), { headers: { Authorization: `Bearer ${token}` }, cache: "no-store", signal });
    } catch {
      throw new IntegrationError(unreachableMessage("Home Assistant", this.base));
    }
  }

  private knownName(state: HassState) {
    return this.live.registeredName(state.entity_id) || str(state.attributes.friendly_name) || this.live.lastName(state.entity_id);
  }

  private nameOf(state: HassState) {
    return this.knownName(state) || humanize(state.entity_id);
  }

  private call(domain: string, service: string, data: Record<string, unknown>, timeoutMs?: number) {
    return this.request(`api/services/${domain}/${service}`, { method: "POST", body: JSON.stringify(data), ...(timeoutMs ? { signal: AbortSignal.timeout(timeoutMs) } : {}) });
  }

  /**
   * Home Assistant skips a service call to an unavailable entity without an error, so the call would look sent and do
   * nothing. A HomeKit accessory that dozes between polls is unavailable most of the time, and a forced poll often
   * reaches it, though its answer can land a moment after the poll returns. So an unavailable entity is polled and
   * given a moment to come back before the command goes; whether it is still unavailable is returned.
   */
  private async reach(entityId: string) {
    const state = this.live.state(entityId) ?? await this.request<HassState>(`api/states/${entityId}`).catch(() => null);
    if (state?.state !== "unavailable") return false;
    await this.call("homeassistant", "update_entity", { entity_id: entityId }, REACH_MS).catch(() => {});
    for (const wait of REACH_CHECKS_MS) {
      if (wait) await new Promise(resolve => setTimeout(resolve, wait));
      const now = await this.request<HassState>(`api/states/${entityId}`).catch(() => null);
      if (now?.state !== "unavailable") return false;
    }
    return true;
  }

  async execute(entityId: string, command: DeviceCommand) {
    const dozing = await this.reach(entityId);
    await this.send(entityId, command);
    if (!dozing) return;
    // Sent anyway, since some integrations act on a call to an unavailable entity; only one still unavailable after it failed.
    const after = await this.request<HassState>(`api/states/${entityId}`).catch(() => null);
    if (after?.state === "unavailable") throw new IntegrationError(`${this.nameOf(after)} is not responding to Home Assistant. Try it from its own remote or app, or check that it has power.`);
  }

  private async send(entityId: string, command: DeviceCommand) {
    const domain = entityId.split(".")[0];
    const target = { entity_id: entityId };
    switch (command.type) {
      case "power":
        if (domain === "climate") {
          const entity = await this.request<HassState>(`api/states/${entityId}`);
          const modes = (entity.attributes.hvac_modes as string[] | undefined) ?? [];
          return void await this.call("climate", "set_hvac_mode", { ...target, hvac_mode: command.on ? modes.find(mode => mode !== "off") ?? "heat" : "off" });
        }
        return void await this.call(domain === "light" ? "light" : "homeassistant", command.on ? "turn_on" : "turn_off", target);
      case "brightness":
        return void await (command.value <= 0
          ? this.call("light", "turn_off", target)
          : this.call("light", "turn_on", { ...target, brightness_pct: clamp(Math.round(command.value), 1, 100) }));
      case "color":
        return void await this.call("light", "turn_on", { ...target, hs_color: [command.hue, command.saturation] });
      case "temperature":
        return void await this.call("light", "turn_on", { ...target, color_temp_kelvin: Math.round(command.kelvin) });
      case "fanSpeed":
        return void await this.call("fan", "set_percentage", { ...target, percentage: clamp(Math.round(command.value), 0, 100) });
      case "targetTemperature":
        return void await this.setTemperature(entityId, command.value);
      case "thermostatMode": {
        const entity = await this.request<HassState>(`api/states/${entityId}`);
        const modes = (entity.attributes.hvac_modes as string[] | undefined) ?? [];
        const hvacMode = command.mode === "auto" ? modes.find(mode => mode === "heat_cool") ?? "auto" : command.mode === "fan" ? "fan_only" : command.mode;
        return void await this.call("climate", "set_hvac_mode", { ...target, hvac_mode: hvacMode });
      }
      case "lock":
        return void await this.call("lock", command.locked ? "lock" : "unlock", target);
      case "cover":
        return void await this.call("cover", `${command.action}_cover`, target);
      case "coverPosition":
        return void await this.call("cover", "set_cover_position", { ...target, position: clamp(Math.round(command.value), 0, 100) });
      case "activate":
        return void await this.call(domain, domain === "button" || domain === "input_button" ? "press" : "turn_on", target);
      case "media":
        return void await this.call("media_player", { play: "media_play", pause: "media_pause", next: "media_next_track", previous: "media_previous_track" }[command.action], target);
      case "seek":
        return void await this.call("media_player", "media_seek", { ...target, seek_position: Math.max(0, command.position) });
      case "volume":
        return void await this.call("media_player", "volume_set", { ...target, volume_level: clamp(command.value, 0, 100) / 100 });
      case "mute":
        return void await this.call("media_player", "volume_mute", { ...target, is_volume_muted: command.on });
      case "output":
        return void await this.call("media_player", "select_source", { ...target, source: command.output });
      case "shuffle":
        return void await this.call("media_player", "shuffle_set", { ...target, shuffle: command.on });
      case "repeat":
        return void await this.call("media_player", "repeat_set", { ...target, repeat: command.mode });
      case "join": {
        const members = command.members.map(parseDeviceId).filter(member => member?.integrationId === this.integrationId).map(member => member!.nativeId);
        return void await this.call("media_player", "join", { ...target, group_members: members });
      }
      case "unjoin":
        return void await this.call("media_player", "unjoin", target);
      case "playMedia":
        // Spotify starts on whichever speaker it last used, then moves; choosing the speaker first can start it paused.
        await this.call("media_player", "play_media", { ...target, media_content_id: command.id, media_content_type: command.mediaType });
        if (command.output) await this.call("media_player", "select_source", { ...target, source: command.output });
        return;
      case "announce": {
        const speech = await this.speechService();
        if (!speech) throw new IntegrationError("Home Assistant has no text-to-speech service yet. Add one, such as Google Translate text-to-speech, under Settings, Devices and services.");
        return void await this.call("tts", "speak", { entity_id: speech, media_player_entity_id: entityId, message: command.message });
      }
      case "vacuum":
        return void await this.call("vacuum", { start: "start", pause: "pause", stop: "stop", dock: "return_to_base", locate: "locate", spot: "clean_spot" }[command.action], target);
      case "vacuumFanSpeed":
        return void await this.call("vacuum", "set_fan_speed", { ...target, fan_speed: command.speed });
      case "vacuumAreas":
        return void await this.call("vacuum", "clean_area", { ...target, cleaning_area_id: command.areas });
      case "thermostatPreset":
        return void await this.call("climate", "set_preset_mode", { ...target, preset_mode: command.preset });
      case "thermostatFan":
        await this.endFanTimer(entityId);
        return void await this.call("climate", "set_fan_mode", { ...target, fan_mode: command.mode });
      case "thermostatFanTimer":
        return void await this.fanTimer(entityId, command.minutes);
      case "alarm": {
        const service = command.action === "disarm" ? "alarm_disarm" : `alarm_arm_${command.mode ?? "home"}`;
        return void await this.call("alarm_control_panel", service, { ...target, ...(command.code ? { code: command.code } : {}) });
      }
      case "todo":
        if (command.action === "add") return void await this.call("todo", "add_item", { ...target, item: command.item });
        if (command.action === "remove") return void await this.call("todo", "remove_item", { ...target, item: command.item });
        return void await this.call("todo", "update_item", { ...target, item: command.item, status: command.action === "check" ? "completed" : "needs_action" });
    }
  }

  /** Ends a timer Hearth started, so it does not turn the fan back later. It needs an administrator's token; without one there is no scripted timer to end. */
  private async endFanTimer(entityId: string) {
    await this.request(`api/events/${FAN_TIMER_EVENT}`, { method: "POST", body: JSON.stringify({ entity_id: entityId }) }).catch(() => {});
  }

  /**
   * Nest runs its fan for a set time itself. Elsewhere Home Assistant runs a script that waits, then turns the fan
   * back to how it was, unless the fan changed or another timer started meanwhile. The script lives in Home
   * Assistant, so it outlasts this request and Hearth's server, but not a restart of Home Assistant.
   */
  private async fanTimer(entityId: string, minutes: number | null) {
    const { attributes } = await this.request<HassState>(`api/states/${entityId}`);
    const modes = strings(attributes.fan_modes);
    const rest = fanRest(modes);
    if (!fanTimeable(modes) || !rest) throw new IntegrationError("This thermostat's fan cannot run on a timer.");
    await this.endFanTimer(entityId);
    const target = { entity_id: entityId };
    if (minutes === 0) return void await this.call("climate", "set_fan_mode", { ...target, fan_mode: rest });
    if (minutes === null) return void await this.call("climate", "set_fan_mode", { ...target, fan_mode: "on" });
    await this.live.waitUntilReady(8000);
    if (this.live.platforms.get(entityId) === "nest") {
      await this.call("nest", "set_fan_timer", { ...target, duration: { minutes } });
    } else {
      const before = str(attributes.fan_mode);
      await this.call("climate", "set_fan_mode", { ...target, fan_mode: "on" });
      await this.live.start({
        type: "execute_script",
        sequence: [
          {
            wait_for_trigger: [
              { trigger: "event", event_type: FAN_TIMER_EVENT, event_data: target },
              { trigger: "state", entity_id: entityId, attribute: "fan_mode", from: "on" },
            ],
            timeout: { minutes },
            continue_on_timeout: true,
          },
          { condition: "template", value_template: "{{ wait.trigger is none }}" },
          { action: "climate.set_fan_mode", target, data: { fan_mode: before && before !== "on" ? before : rest } },
        ],
      }).catch((error: unknown) => {
        throw new IntegrationError(error instanceof HomeAssistantCommandError && error.code === "unauthorized"
          ? "The fan is on, but a timer needs a Home Assistant administrator's token to turn it off again."
          : "The fan is on, but Home Assistant could not start the timer to turn it off again.");
      });
    }
  }

  /** Range thermostats keep their spread: both setpoints move by the same amount. */
  private async setTemperature(entityId: string, value: number) {
    const { attributes } = await this.request<HassState>(`api/states/${entityId}`);
    const low = num(attributes.target_temp_low), high = num(attributes.target_temp_high);
    if (num(attributes.temperature) === null && low !== null && high !== null) {
      const shift = value - (low + high) / 2;
      return this.call("climate", "set_temperature", { entity_id: entityId, target_temp_low: low + shift, target_temp_high: high + shift });
    }
    return this.call("climate", "set_temperature", { entity_id: entityId, temperature: value });
  }
}
