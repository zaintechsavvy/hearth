import type { Device } from "./types";

export const LOW_BATTERY = 20;

export type HealthIssue =
  | { device: Device; problem: "offline"; since: string | null }
  | { device: Device; problem: "battery"; battery: number };

/** Its battery in percent: a battery reading's own value, or the level its integration reports on it. A person's phone is not the home's. */
export function batteryOf(device: Device): number | null {
  if (device.kind === "sensor" && device.sensorClass === "battery") return device.unit === null || device.unit === "%" ? device.value : null;
  if (device.kind === "person") return null;
  return device.battery ?? null;
}

/**
 * What needs looking at: devices that are offline, longest gone first, then batteries under `LOW_BATTERY`, emptiest
 * first. Settings and diagnostic entities that go offline with their device are left out; their battery readings are not.
 */
export function healthIssues(devices: Device[]): HealthIssue[] {
  const offline = devices
    .filter(device => !device.available && !device.auxiliary)
    .map(device => ({ device, problem: "offline" as const, since: device.changedAt ?? null }))
    .sort((a, b) => (a.since ? Date.parse(a.since) : Infinity) - (b.since ? Date.parse(b.since) : Infinity));
  const low = devices.flatMap(device => {
    const battery = device.available ? batteryOf(device) : null;
    return battery !== null && battery < LOW_BATTERY ? [{ device, problem: "battery" as const, battery }] : [];
  }).sort((a, b) => a.battery - b.battery);
  return [...offline, ...low];
}
