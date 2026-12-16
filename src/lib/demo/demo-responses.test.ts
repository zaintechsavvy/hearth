import { describe, expect, it } from "vitest";
import { DemoHome } from "./demo-home";
import { demoPlaces, demoResponse } from "./demo-responses";

const NOW = new Date(2026, 11, 16, 14, 30).getTime();

describe("what the demo answers in place of the API", () => {
  const home = new DemoHome(NOW);

  it("answers the widgets' reads", () => {
    expect(demoResponse("/api/weather?lat=43.65&lon=-79.38", home, NOW)).toMatchObject({ current: { time: "2026-12-16T14:00" }, daily: expect.arrayContaining([expect.objectContaining({ date: "2026-12-16" })]) });
    expect(demoResponse("/api/calendar", home, NOW)).toMatchObject({ calendars: expect.any(Array), errors: [] });
    expect(demoResponse("/api/activity", home, NOW)).toEqual({ entries: home.recent() });
    expect(demoResponse("/api/reminders", home, NOW)).toHaveLength(3);
  });

  it("answers a device's history, list, rooms, and queue", () => {
    const history = demoResponse(`/api/devices/${encodeURIComponent("demo:hall-temp")}/history?range=24h`, home, NOW) as { points: unknown[]; min: number; max: number };
    expect(history.points.length).toBeGreaterThan(100);
    expect(history.min).toBeLessThanOrEqual(history.max);
    expect(demoResponse("/api/devices/demo%3Ashopping/todo?open=3", home, NOW)).toHaveLength(4);
    expect(demoResponse("/api/devices/demo%3Avacuum/vacuum-areas", home, NOW)).toContainEqual({ id: "living_room", name: "Living room" });
    expect(demoResponse("/api/devices/demo%3Amusic/media?title=Slow%20Tide&queue=1", home, NOW)).toMatchObject({ next: { title: "Paper Planes in June" } });
  });

  it("has no answer for anything else, so nothing reaches the server", () => {
    expect(demoResponse("/api/spotify/recent", home, NOW)).toBeUndefined();
    expect(demoResponse("/api/devices/demo%3Aporch/camera/events", home, NOW)).toBeUndefined();
  });

  it("searches a few cities", () => {
    expect(demoPlaces("tor")).toEqual([expect.objectContaining({ name: "Toronto" })]);
    expect(demoPlaces("zz")).toEqual([]);
  });
});
