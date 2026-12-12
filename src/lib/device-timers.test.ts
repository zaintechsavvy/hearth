import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const runCommand = vi.fn(async () => {});
vi.mock("@/lib/home", () => ({ runCommand, readableError: String }));
vi.mock("@/lib/action-helpers", () => ({ authed: vi.fn(), OK: { ok: true } }));
vi.mock("@/lib/household", () => ({ guestCanReach: vi.fn() }));
const { scheduleSwitch } = await import("./device-timers");

beforeEach(() => vi.useFakeTimers());
afterEach(() => {
  vi.useRealTimers();
  runCommand.mockClear();
});

describe("device timers", () => {
  it("switches the device once the time passes", async () => {
    scheduleSwitch("home", "ha:fan.hall", false, 60);
    await vi.advanceTimersByTimeAsync(59_000);
    expect(runCommand).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(1_000);
    expect(runCommand).toHaveBeenCalledWith("home", "ha:fan.hall", { type: "power", on: false }, "a timer");
  });

  it("replaces an earlier timer for the same device", async () => {
    scheduleSwitch("home", "ha:fan.hall", false, 60);
    scheduleSwitch("home", "ha:fan.hall", false, 120);
    await vi.advanceTimersByTimeAsync(60_000);
    expect(runCommand).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(60_000);
    expect(runCommand).toHaveBeenCalledTimes(1);
  });
});
