import { describe, expect, it } from "vitest";
import { DOUBLE_TAP_MS, nextTaps, seekLabel, seekTarget, sideOf, STREAK_MS, type Tap, type Taps } from "./seek-taps";

const run = (taps: Tap[]) => taps.reduce<Taps | null>((last, tap) => nextTaps(last, tap), null);

describe("sideOf", () => {
  it("splits a zone down the middle", () => {
    expect(sideOf(10, 0, 100)).toBe("back");
    expect(sideOf(49, 0, 100)).toBe("back");
    expect(sideOf(50, 0, 100)).toBe("forward");
    expect(sideOf(260, 200, 100)).toBe("forward");
  });

  it("counts taps beyond the zone as the nearer side", () => {
    expect(sideOf(-40, 0, 100)).toBe("back");
    expect(sideOf(400, 0, 100)).toBe("forward");
  });
});

describe("nextTaps", () => {
  it("waits on a single tap", () => {
    expect(run([{ at: 0, side: "forward", position: 30 }])).toEqual({ at: 0, side: "forward", streak: 0, base: 30 });
  });

  it("seeks on a double tap", () => {
    const taps = run([{ at: 0, side: "forward", position: 30 }, { at: 180, side: "forward", position: 30.2 }]);
    expect(taps?.streak).toBe(1);
    expect(seekTarget(taps!, 200)).toBe(40);
  });

  it("leaves two slow taps as single taps", () => {
    const taps = run([{ at: 0, side: "back", position: 30 }, { at: DOUBLE_TAP_MS + 1, side: "back", position: 30 }]);
    expect(taps?.streak).toBe(0);
  });

  it("adds a step for each further tap from where the first seek started", () => {
    const taps = run([
      { at: 0, side: "back", position: 90 },
      { at: 150, side: "back", position: 90 },
      { at: 500, side: "back", position: 80 },
      { at: 900, side: "back", position: 74 },
    ]);
    expect(taps?.streak).toBe(3);
    expect(seekTarget(taps!, 200)).toBe(60);
    expect(seekLabel(taps!)).toBe("−30 s");
  });

  it("starts again once the streak has gone quiet", () => {
    const taps = run([
      { at: 0, side: "forward", position: 10 },
      { at: 150, side: "forward", position: 10 },
      { at: 150 + STREAK_MS + 1, side: "forward", position: 20 },
    ]);
    expect(taps?.streak).toBe(0);
  });

  it("starts from where the track is when the other side is tapped mid-streak", () => {
    const taps = run([
      { at: 0, side: "forward", position: 10 },
      { at: 150, side: "forward", position: 10 },
      { at: 400, side: "back", position: 20 },
    ]);
    expect(taps).toEqual({ at: 400, side: "back", streak: 1, base: 20 });
    expect(seekTarget(taps!, 200)).toBe(10);
  });

  it("seeks at once for a key or a button, and keeps adding", () => {
    const once = run([{ at: 0, side: "forward", position: 10, immediate: true }]);
    expect(once?.streak).toBe(1);
    const thrice = run([0, 300, 600].map(at => ({ at, side: "forward" as const, position: 10, immediate: true })));
    expect(seekTarget(thrice!, 200)).toBe(40);
  });
});

describe("seekTarget", () => {
  it("keeps the seek inside the track", () => {
    expect(seekTarget({ at: 0, side: "back", streak: 2, base: 12 }, 200)).toBe(0);
    expect(seekTarget({ at: 0, side: "forward", streak: 3, base: 185 }, 200)).toBe(200);
  });
});
