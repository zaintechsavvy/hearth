import { describe, expect, it, vi } from "vitest";
import type { CoverDevice } from "@/lib/devices/types";

vi.mock("@/lib/db", () => ({ db: {} }));
vi.mock("@/lib/monitor/monitor", () => ({ monitorRunning: () => false }));

const { garageStep, garageText } = await import("./live-activities");

const garage = (state: CoverDevice["state"], extra: Partial<CoverDevice> = {}): CoverDevice =>
  ({ integrationId: "ha", id: "ha:cover.garage", name: "Garage door", room: null, available: true, kind: "cover", coverClass: "garage", state, position: null, canStop: true, canSetPosition: false, ...extra });
const now = new Date("2026-12-16T12:00:00Z");

describe("garageText", () => {
  it("writes the door's state as the app does", () => {
    expect(garageText(garage("open"))).toBe("Open");
    expect(garageText(garage("closing"))).toBe("Closing");
    expect(garageText(garage("open", { position: 40 }))).toBe("40% open");
    expect(garageText(garage("opening", { position: 40 }))).toBe("Opening");
    expect(garageText(garage("open", { available: false }))).toBe("Not responding");
  });
});

describe("garageStep", () => {
  it("updates an open or moving door, and says when it moves", () => {
    expect(garageStep(null, garage("opening"), now)).toEqual({ event: "update", state: { state: "Opening", since: now.toISOString(), moving: true } });
    expect(garageStep({ state: "Opening", since: "2026-12-16T11:59:50Z", moving: true }, garage("open"), now)?.state).toEqual({ state: "Open", since: now.toISOString(), moving: false });
  });

  it("ends the activity once the door is closed", () => {
    expect(garageStep({ state: "Closing", since: "2026-12-16T11:59:50Z", moving: true }, garage("closed"), now)).toEqual({ event: "end", state: { state: "Closed", since: now.toISOString(), moving: false } });
  });

  it("sends nothing when the activity already shows that state", () => {
    expect(garageStep({ state: "Open", since: "2026-12-16T11:00:00Z", moving: false }, garage("open"), now)).toBeNull();
  });
});
