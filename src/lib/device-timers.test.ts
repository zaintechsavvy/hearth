import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

process.env.NEXT_PHASE = "phase-production-build";
const runCommand = vi.fn(async () => {});
vi.mock("@/lib/home", () => ({ runCommand, readableError: String }));
vi.mock("@/lib/action-helpers", () => ({ authed: vi.fn(), OK: { ok: true } }));
vi.mock("@/lib/household", () => ({ guestCanReach: vi.fn() }));
const { db, runMigrations } = await import("@/lib/db");
const { user } = await import("@/lib/db/schema");
const { fireHostedSwitch, scheduleHostedSwitch, scheduleSwitch, timerCallbackUrl } = await import("./device-timers");

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  runCommand.mockClear();
});

describe("device timers", () => {
  beforeEach(() => vi.useFakeTimers());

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

describe("hosted device timers", () => {
  const home = "home-device-timers";
  const config = { token: "qstash-token", signingKeys: ["c", "n"] as [string, string], api: "https://qstash.upstash.io" };
  const callback = "https://hearth.example/api/timers/fire";

  beforeAll(async () => {
    await runMigrations();
    await db.insert(user).values({ id: home, name: "Owner", email: "device-timers@example.com", emailVerified: true, createdAt: new Date(), updatedAt: new Date() });
  });

  function stubQStash() {
    const published = vi.fn<(url: string, init: RequestInit) => Promise<Response>>(async () => new Response("{}"));
    vi.stubGlobal("fetch", published);
    return () => published.mock.calls.map(([url, init]) => ({ url, delay: (init.headers as Record<string, string>)["upstash-delay"], body: JSON.parse(init.body as string) }));
  }

  it("publishes a delayed callback carrying the timer", async () => {
    const calls = stubQStash();
    await scheduleHostedSwitch(config, callback, home, "ha:fan.hall", false, 60);
    const [call] = calls();
    expect(call.url).toBe(`https://qstash.upstash.io/v2/publish/${callback}`);
    expect(call.delay).toBe("60s");
    expect(call.body).toMatchObject({ homeId: home, deviceId: "ha:fan.hall", on: false });
  });

  it("ignores a callback for a timer that was replaced, and runs the latest once", async () => {
    const calls = stubQStash();
    await scheduleHostedSwitch(config, callback, home, "ha:fan.porch", false, 60);
    await scheduleHostedSwitch(config, callback, home, "ha:fan.porch", false, 120);
    const [first, second] = calls().map(call => call.body);
    expect(await fireHostedSwitch(first)).toBe(false);
    expect(runCommand).not.toHaveBeenCalled();
    expect(await fireHostedSwitch(second)).toBe(true);
    expect(await fireHostedSwitch(second)).toBe(false);
    expect(runCommand).toHaveBeenCalledTimes(1);
    expect(runCommand).toHaveBeenCalledWith(home, "ha:fan.porch", { type: "power", on: false }, "a timer");
  });

  it("keeps timers for different devices apart", async () => {
    const calls = stubQStash();
    await scheduleHostedSwitch(config, callback, home, "ha:fan.a", true, 60);
    await scheduleHostedSwitch(config, callback, home, "ha:fan.b", false, 60);
    for (const { body } of calls()) expect(await fireHostedSwitch(body)).toBe(true);
    expect(runCommand).toHaveBeenCalledTimes(2);
  });

  it("calls back at Hearth's public address", () => {
    expect(timerCallbackUrl({ BETTER_AUTH_URL: "https://hearth.example/" })).toBe(callback);
    expect(timerCallbackUrl({ VERCEL_PROJECT_PRODUCTION_URL: "hearth-you.vercel.app" })).toBe("https://hearth-you.vercel.app/api/timers/fire");
    expect(timerCallbackUrl({})).toBeNull();
  });
});
