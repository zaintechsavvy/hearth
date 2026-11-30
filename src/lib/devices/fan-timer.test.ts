import { describe, expect, it } from "vitest";
import { FAN_OFF, FAN_STOPS, UNTIL_OFF, fanStopIndex, fanStopLabel, fanStopMark } from "./fan-timer";

describe("the fan slider's stops", () => {
  it("runs from off through ten minutes to twelve hours, then until it is turned off", () => {
    expect(FAN_STOPS).toEqual([0, 10, 30, 60, 120, 240, 480, 720, null]);
    expect(FAN_STOPS.map((_, index) => fanStopLabel(index)))
      .toEqual(["Off", "10 min", "30 min", "1 h", "2 h", "4 h", "8 h", "12 h", "Until I turn it off"]);
    expect(FAN_STOPS.map((_, index) => fanStopMark(index))).toEqual(["Off", "10m", "30m", "1h", "2h", "4h", "8h", "12h", "∞"]);
  });

  it("shows an idle fan at off, whatever mode it idles in", () => {
    expect(fanStopIndex("auto", null)).toBe(FAN_OFF);
    expect(fanStopIndex("low", 30)).toBe(FAN_OFF);
    expect(fanStopIndex(null, null)).toBe(FAN_OFF);
  });

  it("shows a fan on without a timer at the far end", () => {
    expect(fanStopIndex("on", null)).toBe(UNTIL_OFF);
  });

  it("shows a timed fan at the timed stop nearest the time left, never off or the far end", () => {
    expect(fanStopIndex("on", 1)).toBe(1);
    expect(fanStopIndex("on", 28)).toBe(2);
    expect(fanStopIndex("on", 50)).toBe(3);
    expect(fanStopIndex("on", 200)).toBe(5);
    expect(fanStopIndex("on", 720)).toBe(7);
    expect(fanStopIndex("on", 5000)).toBe(7);
  });
});
