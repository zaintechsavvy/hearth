import type { TileSize } from "@/lib/dashboard/layout";
import type { Device } from "@/lib/devices/types";

/**
 * How far up a small light tile with no slider fills with its glow: its brightness while on, nothing while off, and
 * null where the tile does not fill at all, because the light only switches or the tile has a slider of its own.
 */
export function brightnessFill(device: Device, size: TileSize): number | null {
  if (size !== "1x1" || device.kind !== "light" || !device.dimmable) return null;
  return device.on && device.available ? Math.min(100, Math.max(0, device.brightness)) : 0;
}
