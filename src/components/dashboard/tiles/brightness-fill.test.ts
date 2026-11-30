import { describe, expect, it } from "vitest";
import type { LightDevice, SwitchDevice } from "@/lib/devices/types";
import { brightnessFill } from "./brightness-fill";

const light = (patch: Partial<LightDevice> = {}) => ({
  id: "ha:light.lamp", kind: "light", name: "Lamp", room: null, available: true, on: true, brightness: 40, dimmable: true, ...patch,
}) as LightDevice;

describe("a small light tile's brightness fill", () => {
  it("fills to the brightness of a dimmable light that is on", () => {
    expect(brightnessFill(light(), "1x1")).toBe(40);
    expect(brightnessFill(light({ brightness: 100 }), "1x1")).toBe(100);
  });

  it("empties when the light is off or not responding", () => {
    expect(brightnessFill(light({ on: false }), "1x1")).toBe(0);
    expect(brightnessFill(light({ available: false }), "1x1")).toBe(0);
  });

  it("does not fill a light that only switches, a switch, or a tile with a slider or room for text", () => {
    expect(brightnessFill(light({ dimmable: false }), "1x1")).toBeNull();
    expect(brightnessFill({ id: "ha:switch.fan", kind: "switch", name: "Fan", room: null, available: true, on: true } as SwitchDevice, "1x1")).toBeNull();
    expect(brightnessFill(light(), "1x2")).toBeNull();
    expect(brightnessFill(light(), "2x1")).toBeNull();
  });
});
