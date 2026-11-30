export function fanDuration(minutes: number) {
  const hours = Math.floor(minutes / 60), rest = Math.round(minutes % 60);
  if (!hours) return `${rest} min`;
  return rest ? `${hours} h ${rest} min` : `${hours} h`;
}

/** Minutes left on a timer ending at `until`, to the nearest, and at least 1 while it runs; null once it has ended. */
export function fanMinutesLeft(until: string | null | undefined, now = Date.now()) {
  const left = until ? Date.parse(until) - now : Number.NaN;
  return left > 0 ? Math.max(1, Math.round(left / 60_000)) : null;
}

/**
 * The fan slider's stops, as the minutes a `thermostatFanTimer` command takes: 0 at the near end puts the fan back to
 * the thermostat's own mode, the timed runs follow, and null at the far end runs it until it is turned off.
 */
export const FAN_STOPS: (number | null)[] = [0, 10, 30, 60, 120, 240, 480, 720, null];
export const FAN_OFF = 0;
export const UNTIL_OFF = FAN_STOPS.length - 1;

export const fanStopLabel = (index: number) => {
  const minutes = FAN_STOPS[index];
  return minutes === null || minutes === undefined ? "Until I turn it off" : minutes === 0 ? "Off" : fanDuration(minutes);
};

export const fanStopMark = (index: number) => {
  const minutes = FAN_STOPS[index];
  return minutes === null || minutes === undefined ? "∞" : minutes === 0 ? "Off" : fanDuration(minutes).replace(" min", "m").replace(" h", "h");
};

/** The stop that shows a fan as it is: off unless it is on, the timed stop nearest the time left, or the far end. */
export function fanStopIndex(mode: string | null, minutesLeft: number | null) {
  if (mode !== "on") return FAN_OFF;
  if (minutesLeft === null) return UNTIL_OFF;
  let best = 1;
  for (let index = 2; index < UNTIL_OFF; index++) {
    if (Math.abs(FAN_STOPS[index]! - minutesLeft) < Math.abs(FAN_STOPS[best]! - minutesLeft)) best = index;
  }
  return best;
}
