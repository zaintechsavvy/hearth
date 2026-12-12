import type { CameraEvent, EventGroup } from "@/lib/cameras/camera-events";
import type { CameraDevice } from "@/lib/devices/types";

export interface FrigateCamera {
  /** Frigate's own key for the camera, used in every API path. */
  id: string;
  name: string;
  enabled: boolean;
  /** The go2rtc restream Frigate plays it live from, or null when it has none and only MJPEG works. */
  stream: string | null;
}

/** Frigate only accepts these characters in camera names, so anything else never reaches a URL. */
export const CAMERA_NAME = /^[\w-]+$/;
export const EVENT_ID = /^[\w.-]+$/;

const GROUP_LABELS: Record<EventGroup, string[]> = {
  person: ["person"],
  car: ["car", "truck", "motorcycle", "bus"],
  animal: ["animal", "bird", "cat", "dog", "horse", "sheep", "cow", "bear", "deer", "fox", "goat", "rabbit", "raccoon", "squirrel", "skunk", "kangaroo"],
  package: ["package"],
};

const record = (value: unknown): Record<string, unknown> => value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : {};
const str = (value: unknown) => typeof value === "string" && value ? value : null;
const num = (value: unknown) => typeof value === "number" && Number.isFinite(value) ? value : null;
const iso = (seconds: unknown) => num(seconds) === null ? null : new Date((seconds as number) * 1000).toISOString();

/** `front_door` as "Front door". */
export function humanize(id: string) {
  const words = id.replace(/_+/g, " ").trim();
  return words ? words[0].toUpperCase() + words.slice(1) : id;
}

/**
 * The cameras in `/api/config`. Frigate 0.15 and later list a camera's restreams under `live.streams`; earlier versions
 * name one as `live.stream_name`, and either only counts when go2rtc really has it.
 */
export function parseFrigateConfig(config: unknown): FrigateCamera[] {
  const root = record(config);
  const restreams = new Set(Object.keys(record(record(root.go2rtc).streams)));
  const order = (raw: unknown) => num(record(record(raw).ui).order) ?? 0;
  return Object.entries(record(root.cameras))
    .filter(([id]) => CAMERA_NAME.test(id))
    .sort(([, a], [, b]) => order(a) - order(b))
    .map(([id, raw]) => {
      const camera = record(raw);
      const live = record(camera.live);
      const candidates = [str(live.stream_name), ...Object.values(record(live.streams)).map(str), id];
      return {
        id,
        name: str(camera.friendly_name) ?? humanize(id),
        enabled: camera.enabled !== false,
        stream: candidates.find(name => name !== null && restreams.has(name)) ?? null,
      };
    });
}

export function mapFrigateCamera(integrationId: string, camera: FrigateCamera): CameraDevice {
  return { id: `${integrationId}:${camera.id}`, integrationId, name: camera.name, room: null, available: camera.enabled, kind: "camera", streamable: true, events: true };
}

export function groupOf(label: string): EventGroup | null {
  return (Object.keys(GROUP_LABELS) as EventGroup[]).find(group => GROUP_LABELS[group].includes(label)) ?? null;
}

/** Frigate's labels for Hearth's groups, for the `labels` filter of `/api/events`. */
export function labelsFor(groups: EventGroup[]) {
  return [...new Set(groups.flatMap(group => GROUP_LABELS[group]))];
}

/** `sub_label` is a name in older Frigate and `[name, score]` since 0.14. */
function subLabel(value: unknown) {
  return Array.isArray(value) ? str(value[0]) : str(value);
}

/** `/api/events`, newest first. `names` gives each camera's name by its Frigate key. */
export function parseFrigateEvents(events: unknown, names: Map<string, string> = new Map()): CameraEvent[] {
  if (!Array.isArray(events)) return [];
  return events.flatMap(raw => {
    const event = record(raw);
    const id = str(event.id), camera = str(event.camera), label = str(event.label), start = iso(event.start_time);
    if (!id || !EVENT_ID.test(id) || !camera || !label || !start) return [];
    const data = record(event.data);
    return [{
      id,
      camera: names.get(camera) ?? humanize(camera),
      label,
      group: groupOf(label),
      subLabel: subLabel(event.sub_label),
      score: num(data.top_score) ?? num(event.top_score) ?? num(data.score),
      start,
      end: iso(event.end_time),
      zones: Array.isArray(event.zones) ? event.zones.filter((zone): zone is string => typeof zone === "string") : [],
      snapshot: event.has_snapshot === true,
      clip: event.has_clip === true,
    }];
  }).sort((a, b) => b.start.localeCompare(a.start));
}
