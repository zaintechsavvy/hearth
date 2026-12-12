import type { HueSaturation } from "./color";

export type TemperatureUnit = "C" | "F";
export type ThermostatMode = "off" | "heat" | "cool" | "auto" | "dry" | "fan";
export type ThermostatAction = "heating" | "cooling" | "drying" | "fan" | "idle" | "off";

interface DeviceBase {
  /** `<integrationId>:<native id>`, stable across polls. */
  id: string;
  integrationId: string;
  name: string;
  /** The room or area, when the integration knows it. */
  room: string | null;
  available: boolean;
  /** A settings or diagnostic entity, or one hidden in its source, such as "Restart" or "Firmware". */
  auxiliary?: boolean;
  /** The name is made up from the integration's id, so it never replaces a real one already shown. */
  nameGuessed?: boolean;
  /** What the integration calls it, when the name was changed in Hearth. */
  sourceName?: string;
  /** The integration's room, when the room was changed in Hearth. */
  sourceRoom?: string | null;
  /** When its state last changed, as the integration records it; the same on every screen. */
  changedAt?: string;
  /** Muted in Activity. */
  quiet?: boolean;
  /** The integration's kind, when Hearth shows the device as another on/off kind. */
  sourceKind?: SwitchableKind;
  /** Its battery in percent, when the integration reports one on the device itself. */
  battery?: number | null;
}

export interface LightDevice extends DeviceBase {
  kind: "light";
  on: boolean;
  dimmable: boolean;
  /** 0 to 100. */
  brightness: number;
  supportsColor: boolean;
  /** The current colour, when the light reports one. */
  color: HueSaturation | null;
  /** Whether it is showing a colour or a shade of white, when it can do either. */
  colorMode: "color" | "white" | null;
  /** The white temperatures it accepts, in kelvin; null when it has no white control. */
  temperatureRange: { min: number; max: number } | null;
  /** The current white temperature in kelvin, when it reports one. */
  temperature: number | null;
}

/** Devices that only switch on and off at heart, which can be shown as one another. */
export const SWITCHABLE_KINDS = ["light", "switch", "fan"] as const;
export type SwitchableKind = (typeof SWITCHABLE_KINDS)[number];
export const isSwitchableKind = (kind: string): kind is SwitchableKind => (SWITCHABLE_KINDS as readonly string[]).includes(kind);

/** The same device as another on/off kind: what it can still do carries over, and what the new kind cannot do is dropped. */
export function showAs(device: LightDevice | SwitchDevice | FanDevice, kind: SwitchableKind): LightDevice | SwitchDevice | FanDevice {
  const { integrationId, id, name, nameGuessed, room, available, auxiliary, sourceName, sourceRoom } = device;
  const base = { integrationId, id, name, nameGuessed, room, available, auxiliary, sourceName, sourceRoom, sourceKind: device.sourceKind ?? device.kind };
  const level = device.kind === "light" ? device.brightness : device.kind === "fan" ? device.speed : device.on ? 100 : 0;
  const adjustable = device.kind === "light" ? device.dimmable : device.kind === "fan" && device.adjustable;
  if (kind === "switch") return { ...base, kind, on: device.on };
  if (kind === "fan") return { ...base, kind, on: device.on, adjustable: false, speed: device.on ? 100 : 0 };
  return { ...base, kind, on: device.on, dimmable: device.kind === "light" && adjustable, brightness: device.kind === "light" ? level : device.on ? 100 : 0, supportsColor: false, color: null, colorMode: null, temperatureRange: null, temperature: null };
}

export interface SwitchDevice extends DeviceBase {
  kind: "switch";
  on: boolean;
}

export interface FanDevice extends DeviceBase {
  kind: "fan";
  on: boolean;
  adjustable: boolean;
  /** 0 to 100. */
  speed: number;
}

export interface ThermostatDevice extends DeviceBase {
  kind: "thermostat";
  unit: TemperatureUnit;
  current: number | null;
  target: number | null;
  min: number;
  max: number;
  step: number;
  mode: ThermostatMode;
  modes: ThermostatMode[];
  action: ThermostatAction | null;
  /** The room's humidity as a percentage, when the thermostat measures it. */
  humidity: number | null;
  /** Named settings such as eco, away, or sleep, as the thermostat calls them; empty when it has none. */
  preset: string | null;
  presets: string[];
  /** How its fan runs, such as auto, low, or high; empty when its fan cannot be set. */
  fanMode: string | null;
  fanModes: string[];
  /** How a fan timer runs: the thermostat's own, or Home Assistant turning the fan back after a delay. Absent when the fan has no on mode to time. */
  fanTimer?: "native" | "scripted";
  /** When a running fan timer ends, as an ISO time; null when the fan runs untimed or not at all. */
  fanUntil?: string | null;
}

export type LockState = "locked" | "unlocked" | "locking" | "unlocking" | "jammed" | "open" | "unknown";

export interface LockDevice extends DeviceBase {
  kind: "lock";
  state: LockState;
}

export type CoverClass = "garage" | "door" | "gate" | "blind" | "shade" | "curtain" | "window" | "other";
export type CoverState = "open" | "closed" | "opening" | "closing" | "stopped" | "unknown";

export interface CoverDevice extends DeviceBase {
  kind: "cover";
  coverClass: CoverClass;
  state: CoverState;
  /** 0 is closed, 100 is open; null when the device does not report it. */
  position: number | null;
  canStop: boolean;
  canSetPosition: boolean;
}

export type BinarySensorClass = "door" | "window" | "garage" | "opening" | "motion" | "occupancy" | "leak" | "smoke" | "other";

export interface BinarySensorDevice extends DeviceBase {
  kind: "binary_sensor";
  sensorClass: BinarySensorClass;
  /** Open, motion detected, leak detected, and so on. */
  active: boolean;
}

export type SensorClass = "temperature" | "humidity" | "battery" | "illuminance" | "power" | "energy" | "co2" | "pm25" | "other";

export interface SensorDevice extends DeviceBase {
  kind: "sensor";
  sensorClass: SensorClass;
  value: number | null;
  unit: string | null;
}

export interface CameraDevice extends DeviceBase {
  kind: "camera";
  /** False when the integration can see the camera but cannot relay its video, as with Matter cameras today. */
  streamable: boolean;
  /** It keeps a list of what it detected, served by `/api/devices/<id>/camera/events`, as Frigate cameras do. */
  events?: boolean;
}

export type EventClass = "doorbell" | "button" | "motion" | "other";
/** How a button was pressed. */
export type Press = "single" | "double" | "long";

export interface EventDevice extends DeviceBase {
  kind: "event";
  eventClass: EventClass;
  /** ISO time of the last event. */
  last: string | null;
  /** How the last event pressed the button: null when it was not a press of its own, such as a release; absent when the integration does not say. */
  press?: Press | null;
  /** The presses the button reports, when the integration says. */
  presses?: Press[];
  /** The camera chosen for a doorbell in Hearth, as a device id. */
  camera?: string;
  /** A doorbell whose call leaves out Listen (the speaker) or Talk (the microphone). */
  hideListen?: boolean;
  hideTalk?: boolean;
  /** A sensor or button shown as a doorbell in Hearth; its integration files it as this kind. */
  doorbellFrom?: "binary_sensor" | "event";
}

export type SceneVariant = "scene" | "script" | "button";

export interface SceneDevice extends DeviceBase {
  kind: "scene";
  variant: SceneVariant;
}

export type MediaState = "playing" | "paused" | "idle" | "off";
export type RepeatMode = "off" | "all" | "one";

export interface MediaPlayerDevice extends DeviceBase {
  kind: "media_player";
  state: MediaState;
  title: string | null;
  artist: string | null;
  album?: string | null;
  /** An address the browser can load the cover from, which changes with the track. */
  artwork: string | null;
  /** Seconds into the track at `positionAt`; the browser runs the clock forward while it plays. */
  position: number | null;
  positionAt: string | null;
  duration: number | null;
  /** 0 to 100, or null when the player has no volume. */
  volume: number | null;
  muted?: boolean | null;
  /** Where it can play: speakers, Bluetooth devices, or a receiver's inputs, as the integration names them. */
  outputs: string[];
  output: string | null;
  shuffle: boolean | null;
  repeat: RepeatMode | null;
  /** Players playing together, leader first, as device ids; empty when it plays alone. */
  group: string[];
  /** What is playing, as the player can be asked to play it again. */
  media: { id: string; type: string } | null;
  /** The integration behind it inside its source, such as `spotify` or `cast` in Home Assistant. */
  platform?: string;
  can: {
    pause: boolean; seek: boolean; next: boolean; previous: boolean; volume: boolean; output: boolean;
    shuffle: boolean; repeat: boolean; group: boolean; play: boolean;
    /** It can say what plays next, as Music Assistant players can. */
    queue: boolean;
    mute?: boolean;
    /** It has a music library to browse with `Provider.browseMedia`, and to search with `Provider.searchMedia`. */
    browse?: boolean;
    search?: boolean;
  };
}

export interface PersonDevice extends DeviceBase {
  kind: "person";
  home: boolean;
  /** The zone they are in when away, such as Work; null when the zone is unknown. */
  place: string | null;
  /** An address the browser can load their picture from. */
  picture: string | null;
  /** When they arrived or left. */
  since: string | null;
  /** Their phone's battery, when its tracker reports one. */
  battery: number | null;
}

export type VacuumState = "cleaning" | "docked" | "returning" | "paused" | "idle" | "error";

export interface VacuumDevice extends DeviceBase {
  kind: "vacuum";
  state: VacuumState;
  battery: number | null;
  /** Suction power, as the vacuum names its levels; empty when it has only one. */
  fanSpeed: string | null;
  fanSpeeds: string[];
  /** `spot` cleans around where it stands; `areas` cleans chosen rooms, which `Provider.vacuumAreas` lists. */
  can: { start: boolean; pause: boolean; stop: boolean; dock: boolean; locate: boolean; spot: boolean; areas: boolean };
}

export type AlarmState = "disarmed" | "armed_home" | "armed_away" | "armed_night" | "armed_vacation" | "arming" | "pending" | "triggered" | "disarming";
export type ArmMode = "home" | "away" | "night" | "vacation";

export interface AlarmDevice extends DeviceBase {
  kind: "alarm";
  state: AlarmState;
  modes: ArmMode[];
  /** The alarm's own code: digits, any text, or none needed. */
  codeFormat: "number" | "text" | null;
  /** Whether arming asks for the code too, not only disarming. */
  codeToArm: boolean;
}

export interface TodoDevice extends DeviceBase {
  kind: "todo";
  /** Items not checked off yet. */
  open: number;
  can: { add: boolean; remove: boolean; check: boolean };
}

export interface TodoItem {
  uid: string;
  summary: string;
  done: boolean;
}

export type Device =
  | LightDevice | SwitchDevice | FanDevice | ThermostatDevice
  | LockDevice | CoverDevice | BinarySensorDevice | SensorDevice | CameraDevice | EventDevice | SceneDevice | MediaPlayerDevice
  | PersonDevice | VacuumDevice | AlarmDevice | TodoDevice;
export type DeviceKind = Device["kind"];

export type DeviceCommand =
  | { type: "power"; on: boolean }
  | { type: "brightness"; value: number }
  | { type: "color"; hue: number; saturation: number }
  | { type: "temperature"; kelvin: number }
  | { type: "fanSpeed"; value: number }
  | { type: "targetTemperature"; value: number }
  | { type: "thermostatMode"; mode: ThermostatMode }
  | { type: "lock"; locked: boolean }
  | { type: "cover"; action: "open" | "close" | "stop" }
  | { type: "coverPosition"; value: number }
  | { type: "activate" }
  | { type: "media"; action: "play" | "pause" | "next" | "previous" }
  | { type: "seek"; position: number }
  | { type: "volume"; value: number }
  | { type: "mute"; on: boolean }
  | { type: "output"; output: string }
  | { type: "shuffle"; on: boolean }
  | { type: "repeat"; mode: RepeatMode }
  /** Adds players to this one's group; `members` are device ids. */
  | { type: "join"; members: string[] }
  | { type: "unjoin" }
  /** `output` moves the music there once it starts, for players such as Spotify whose outputs are other speakers. */
  | { type: "playMedia"; id: string; mediaType: string; output?: string }
  | { type: "announce"; message: string }
  | { type: "vacuum"; action: "start" | "pause" | "stop" | "dock" | "locate" | "spot" }
  | { type: "vacuumFanSpeed"; speed: string }
  /** Cleans these rooms only; `areas` are the integration's own area ids. */
  | { type: "vacuumAreas"; areas: string[] }
  | { type: "thermostatPreset"; preset: string }
  | { type: "thermostatFan"; mode: string }
  /** Runs the fan for `minutes`, or until turned off when null; 0 stops it. */
  | { type: "thermostatFanTimer"; minutes: number | null }
  /** `code` is the alarm's own code, when it has one. */
  | { type: "alarm"; action: "arm" | "disarm"; mode?: ArmMode; code?: string }
  /** `item` is the item's uid, or the text of a new one. */
  | { type: "todo"; action: "add" | "check" | "uncheck" | "remove"; item: string };

/** Changes that open the home up. The UI confirms them, and the assistant leaves them to a person. */
export function isSensitive(device: Device, command: DeviceCommand) {
  if (command.type === "lock") return !command.locked;
  if (command.type === "alarm") return command.action === "disarm";
  if (device.kind !== "cover" || !["garage", "door", "gate"].includes(device.coverClass)) return false;
  return (command.type === "cover" && command.action === "open") || (command.type === "coverPosition" && command.value > 0);
}

const QUIET_SENSORS: SensorClass[] = ["battery", "power", "energy", "other"];

/** Whether a new device starts on the dashboard; the rest start hidden and can be shown from Edit. */
export function shownByDefault(device: Device) {
  if (device.auxiliary || !device.available) return false;
  switch (device.kind) {
    case "sensor":
      return !QUIET_SENSORS.includes(device.sensorClass);
    case "binary_sensor":
      return device.sensorClass !== "other";
    case "event":
      return device.eventClass === "doorbell";
    case "scene":
      return device.variant === "scene";
    default:
      return true;
  }
}

export function deviceId(integrationId: string, nativeId: string) {
  return `${integrationId}:${nativeId}`;
}

export function parseDeviceId(id: string) {
  const split = id.indexOf(":");
  if (split < 1) return null;
  return { integrationId: id.slice(0, split), nativeId: id.slice(split + 1) };
}

/** The state a command should produce, used for optimistic UI and the demo home. */
export function applyCommand<T extends Device>(device: T, command: DeviceCommand): T {
  switch (command.type) {
    case "power":
      if (device.kind !== "light" && device.kind !== "switch" && device.kind !== "fan" && device.kind !== "thermostat") return device;
      if (device.kind === "thermostat") return { ...device, mode: command.on ? device.modes.find(mode => mode !== "off") ?? "heat" : "off" };
      if (device.kind === "fan") return { ...device, on: command.on, speed: command.on ? device.speed || 100 : device.speed };
      return { ...device, on: command.on };
    case "brightness":
      return device.kind === "light" ? { ...device, brightness: command.value, on: command.value > 0 } : device;
    case "color":
      return device.kind === "light" ? { ...device, on: true, color: { hue: command.hue, saturation: command.saturation }, colorMode: "color" } : device;
    case "temperature":
      return device.kind === "light" && device.temperatureRange
        ? { ...device, on: true, temperature: clamp(command.kelvin, device.temperatureRange.min, device.temperatureRange.max), colorMode: "white" }
        : device;
    case "fanSpeed":
      return device.kind === "fan" ? { ...device, speed: command.value, on: command.value > 0 } : device;
    case "targetTemperature":
      return device.kind === "thermostat" ? { ...device, target: clamp(command.value, device.min, device.max) } : device;
    case "thermostatMode":
      return device.kind === "thermostat" ? { ...device, mode: command.mode } : device;
    case "lock":
      return device.kind === "lock" ? { ...device, state: command.locked ? "locked" : "unlocked" } : device;
    case "cover":
      if (device.kind !== "cover") return device;
      return { ...device, state: command.action === "open" ? "opening" : command.action === "close" ? "closing" : "stopped" };
    case "coverPosition":
      return device.kind === "cover" ? { ...device, position: clamp(command.value, 0, 100), state: command.value === 0 ? "closed" : "open" } : device;
    case "activate":
      return device;
    case "media":
      if (device.kind !== "media_player" || command.action === "next" || command.action === "previous") return device;
      return { ...device, state: command.action === "play" ? "playing" : "paused", position: livePosition(device), positionAt: new Date().toISOString() };
    case "seek":
      return device.kind === "media_player" ? { ...device, position: command.position, positionAt: new Date().toISOString() } : device;
    case "volume":
      return device.kind === "media_player" ? { ...device, volume: clamp(command.value, 0, 100) } : device;
    case "mute":
      return device.kind === "media_player" ? { ...device, muted: command.on } : device;
    case "output":
      return device.kind === "media_player" ? { ...device, output: command.output } : device;
    case "shuffle":
      return device.kind === "media_player" ? { ...device, shuffle: command.on } : device;
    case "repeat":
      return device.kind === "media_player" ? { ...device, repeat: command.mode } : device;
    case "join":
      return device.kind === "media_player" ? { ...device, group: [...new Set([device.id, ...device.group, ...command.members])] } : device;
    case "unjoin":
      return device.kind === "media_player" ? { ...device, group: [] } : device;
    case "playMedia":
      return device.kind === "media_player" ? { ...device, state: "playing", output: command.output ?? device.output } : device;
    case "announce":
      return device;
    case "vacuum":
      if (device.kind !== "vacuum") return device;
      return { ...device, state: ({ start: "cleaning", pause: "paused", stop: "idle", dock: "returning", locate: device.state, spot: "cleaning" } as const)[command.action] };
    case "vacuumFanSpeed":
      return device.kind === "vacuum" ? { ...device, fanSpeed: command.speed } : device;
    case "vacuumAreas":
      return device.kind === "vacuum" ? { ...device, state: "cleaning" } : device;
    case "thermostatPreset":
      return device.kind === "thermostat" ? { ...device, preset: command.preset } : device;
    case "thermostatFan":
      return device.kind === "thermostat" ? { ...device, fanMode: command.mode, ...("fanUntil" in device ? { fanUntil: null } : {}) } : device;
    case "thermostatFanTimer":
      if (device.kind !== "thermostat") return device;
      return {
        ...device,
        fanMode: command.minutes === 0 ? fanRest(device.fanModes) ?? device.fanMode : "on",
        fanUntil: command.minutes ? new Date(Date.now() + command.minutes * 60_000).toISOString() : null,
      };
    case "alarm":
      if (device.kind !== "alarm") return device;
      return { ...device, state: command.action === "disarm" ? "disarmed" : command.mode === "away" || command.mode === "vacation" ? "arming" : `armed_${command.mode ?? "home"}` };
    case "todo":
      if (device.kind !== "todo") return device;
      return { ...device, open: Math.max(0, device.open + (command.action === "add" || command.action === "uncheck" ? 1 : command.action === "check" ? -1 : 0)) };
  }
}

/** Where a track is now, in seconds: the reported position plus the time it has been playing since. */
export function livePosition(device: MediaPlayerDevice, now = Date.now()) {
  if (device.position === null) return null;
  const elapsed = device.state === "playing" && device.positionAt ? Math.max(0, (now - Date.parse(device.positionAt)) / 1000) : 0;
  const at = device.position + elapsed;
  return device.duration ? Math.min(at, device.duration) : at;
}

/** The mode a timed fan goes back to when it stops: auto where the thermostat has it, otherwise off. */
export const fanRest = (modes: string[]) => modes.find(mode => mode === "auto") ?? modes.find(mode => mode === "off") ?? null;

/** Whether a fan can be timed: it needs an on mode, and a mode to go back to. */
export const fanTimeable = (modes: string[]) => modes.includes("on") && fanRest(modes) !== null;

export function clamp(value: number, min: number, max: number) {
  return Math.min(max, Math.max(min, value));
}
