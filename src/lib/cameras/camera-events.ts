export type EventGroup = "person" | "car" | "animal" | "package";

/** Something a camera's detector saw, as `/api/devices/<id>/camera/events` lists it, newest first. */
export interface CameraEvent {
  id: string;
  /** The camera's name. */
  camera: string;
  /** What was detected, as the detector names it: "person", "dog". */
  label: string;
  group: EventGroup | null;
  /** Who or what exactly, when recognised, such as a face or a licence plate. */
  subLabel: string | null;
  /** The detector's best confidence, from 0 to 1. */
  score: number | null;
  start: string;
  /** Null while it is still in view. */
  end: string | null;
  zones: string[];
  snapshot: boolean;
  clip: boolean;
}

export const EVENT_GROUPS: { value: EventGroup; label: string }[] = [
  { value: "person", label: "People" },
  { value: "car", label: "Cars" },
  { value: "animal", label: "Animals" },
  { value: "package", label: "Packages" },
];

export const EVENT_FILES = ["thumbnail.jpg", "snapshot.jpg", "clip.mp4"] as const;
export type EventFile = typeof EVENT_FILES[number];

export const eventMediaPath = (deviceId: string, event: string, file: EventFile) =>
  `/api/devices/${encodeURIComponent(deviceId)}/camera/events/${encodeURIComponent(event)}/${file}`;
