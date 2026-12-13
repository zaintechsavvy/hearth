import type { Device } from "./types";

/** A fan timer Hearth started, as it keeps it: which thermostat, when it started, and when Home Assistant turns the fan back. */
export interface FanTimer {
  deviceId: string;
  startedAt: Date;
  endsAt: Date;
}

/** How long after a timer starts a fan that is not on yet is taken as still catching up rather than turned back. */
const CATCH_UP_MS = 60_000;

/**
 * Lays the end of each fan timer Hearth started over its thermostat, and names the timers that are over: past their
 * end, or with the fan turned back from on since. A thermostat that reports its own timer's end is left as it reports;
 * one yet to report its fan on is shown running until `CATCH_UP_MS` is out.
 */
export function withFanTimers(devices: Device[], timers: FanTimer[], now = Date.now()) {
  const byDevice = new Map(timers.map(timer => [timer.deviceId, timer]));
  const ended = timers.filter(timer => timer.endsAt.getTime() <= now).map(timer => timer.deviceId);
  if (byDevice.size === 0) return { devices, ended };
  const shown = devices.map(device => {
    const timer = byDevice.get(device.id);
    if (!timer || device.kind !== "thermostat" || !device.fanTimer || device.fanUntil || timer.endsAt.getTime() <= now) return device;
    if (device.fanMode !== "on" && now - timer.startedAt.getTime() > CATCH_UP_MS) {
      ended.push(device.id);
      return device;
    }
    return { ...device, fanMode: "on", fanUntil: timer.endsAt.toISOString() };
  });
  return { devices: shown, ended };
}
