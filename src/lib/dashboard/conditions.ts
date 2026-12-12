import type { Device } from "@/lib/devices/types";
import type { DeviceState, ScreenKind, TileConfig, TileWhen } from "./layout";

const OPENINGS = new Set(["door", "window", "garage", "opening"]);

/** The states a tile's "Show when" can ask of this device; none for a device it cannot follow. */
export function statesOf(device: Device): DeviceState[] {
  switch (device.kind) {
    case "light":
    case "switch":
    case "fan":
    case "media_player":
      return ["on", "off"];
    case "binary_sensor":
      return OPENINGS.has(device.sensorClass) ? ["open", "closed"] : ["on", "off"];
    case "cover":
      return ["open", "closed"];
    case "lock":
      return ["locked", "unlocked"];
    case "sensor":
    case "thermostat":
      return ["above", "below"];
    default:
      return [];
  }
}

/** Whether a device is in a state now. A device that is offline is in none. */
export function inState(device: Device, is: DeviceState, value?: number): boolean {
  if (!device.available) return false;
  const on = is === "on" || is === "open";
  switch (device.kind) {
    case "light":
    case "switch":
    case "fan":
      return (is === "on" || is === "off") && device.on === on;
    case "media_player":
      return (is === "on" || is === "off") && (device.state === "playing") === on;
    case "binary_sensor":
      return statesOf(device).includes(is) && device.active === on;
    case "cover":
      return is === "open" ? device.state !== "closed" && device.state !== "unknown" : is === "closed" && device.state === "closed";
    case "lock":
      return is === "locked" ? device.state === "locked" : is === "unlocked" && (device.state === "unlocked" || device.state === "open");
    case "sensor":
    case "thermostat": {
      const reading = device.kind === "sensor" ? device.value : device.current;
      if (reading === null || value === undefined) return false;
      return is === "above" ? reading > value : is === "below" && reading < value;
    }
    default:
      return false;
  }
}

export function shownNow(when: TileWhen | undefined, deviceOf: (id: string) => Device | undefined, screen: ScreenKind): boolean {
  if (when?.screen && when.screen !== screen) return false;
  if (!when?.device) return true;
  const device = deviceOf(when.device.id);
  return device !== undefined && inState(device, when.device.is, when.device.value);
}

/** The tiles whose "Show when" does not hold right now. */
export function hiddenNow(tiles: TileConfig[], deviceOf: (id: string) => Device | undefined, screen: ScreenKind): ReadonlySet<string> {
  return new Set(tiles.filter(tile => !shownNow(tile.when, deviceOf, screen)).map(tile => tile.id));
}
