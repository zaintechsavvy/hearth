import { describe, expect, it } from "vitest";
import config from "./fixtures/config.json";
import events from "./fixtures/events.json";
import { groupOf, labelsFor, mapFrigateCamera, parseFrigateConfig, parseFrigateEvents } from "./mapping";

describe("parseFrigateConfig", () => {
  it("lists cameras in Frigate's UI order with the restream each plays from", () => {
    expect(parseFrigateConfig(config)).toEqual([
      { id: "front_door", name: "Front door", enabled: true, stream: "front_door" },
      { id: "driveway", name: "Driveway", enabled: true, stream: "driveway_main" },
      { id: "garden", name: "Garden", enabled: false, stream: null },
    ]);
  });

  it("falls back to a restream named after the camera, and tolerates a config with no cameras", () => {
    expect(parseFrigateConfig({ go2rtc: { streams: { porch: [] } }, cameras: { porch: {} } })).toEqual([{ id: "porch", name: "Porch", enabled: true, stream: "porch" }]);
    expect(parseFrigateConfig(null)).toEqual([]);
  });

  it("maps a camera to a streamable Hearth camera with events", () => {
    expect(mapFrigateCamera("f", { id: "garden", name: "Garden", enabled: false, stream: null })).toEqual({
      id: "f:garden", integrationId: "f", name: "Garden", room: null, available: false, kind: "camera", streamable: true, events: true,
    });
  });
});

describe("parseFrigateEvents", () => {
  const names = new Map(parseFrigateConfig(config).map(camera => [camera.id, camera.name]));

  it("reads events newest first and drops ones without a safe id, a label, or a start", () => {
    const parsed = parseFrigateEvents(events, names);
    expect(parsed.map(event => event.id)).toEqual(["1765541400.004512-a8d7x1", "1765540800.512341-k3j9qz", "1765539000.9-zz11yy"]);
  });

  it("reads both sub label shapes, the top score, and times as ISO", () => {
    const [car, person, dog] = parseFrigateEvents(events, names);
    expect(person).toEqual({
      id: "1765540800.512341-k3j9qz", camera: "Front door", label: "person", group: "person", subLabel: "Alex", score: 0.87,
      start: "2025-12-12T12:00:00.512Z", end: "2025-12-12T12:00:23.100Z", zones: ["porch"], snapshot: true, clip: true,
    });
    expect(car).toMatchObject({ camera: "Driveway", group: "car", subLabel: "ABC 123", score: 0.74, end: null, snapshot: false, clip: true });
    expect(dog).toMatchObject({ group: "animal", subLabel: null, score: null, zones: ["lawn"], clip: false });
  });

  it("answers an empty list for anything but an array", () => {
    expect(parseFrigateEvents({ message: "Unauthorized" })).toEqual([]);
  });
});

describe("labels", () => {
  it("maps Hearth's groups to Frigate's labels and back", () => {
    expect(labelsFor(["person", "package"])).toEqual(["person", "package"]);
    expect(labelsFor(["car"])).toContain("truck");
    expect(groupOf("cat")).toBe("animal");
    expect(groupOf("umbrella")).toBeNull();
  });
});
