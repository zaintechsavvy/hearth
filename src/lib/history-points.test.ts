import { describe, expect, it } from "vitest";
import { chartPoints, mergeHistory } from "./history-points";

const at = (minute: number, second = 0) => Date.UTC(2026, 10, 28, 12, minute, second);

describe("merging an integration's history with Hearth's readings", () => {
  it("fills the integration's gaps with Hearth's readings, in time order", () => {
    expect(mergeHistory([{ t: at(10), v: 20 }, { t: at(30), v: 21 }], [{ t: at(0), v: 19 }, { t: at(20), v: 20.5 }]))
      .toEqual([{ t: at(0), v: 19 }, { t: at(10), v: 20 }, { t: at(20), v: 20.5 }, { t: at(30), v: 21 }]);
  });

  it("keeps the integration's point when both have one in the same minute", () => {
    expect(mergeHistory([{ t: at(10, 5), v: 20 }], [{ t: at(10, 40), v: 20.2 }, { t: at(11), v: 20.4 }]))
      .toEqual([{ t: at(10, 5), v: 20 }, { t: at(11), v: 20.4 }]);
  });

  it("drops a point repeated at the same moment", () => {
    expect(mergeHistory([{ t: at(10), v: 20 }, { t: at(10), v: 20 }], [])).toEqual([{ t: at(10), v: 20 }]);
  });

  it("uses Hearth's readings alone when the integration has none", () => {
    expect(mergeHistory([], [{ t: at(1), v: 19 }, { t: at(2), v: 19.5 }])).toEqual([{ t: at(1), v: 19 }, { t: at(2), v: 19.5 }]);
  });
});

describe("the points a history chart draws", () => {
  it("draws two or more points as they are", () => {
    const points = [{ t: at(0), v: 19 }, { t: at(5), v: 20 }];
    expect(chartPoints(points, 21, null, at(10))).toBe(points);
  });

  it("draws the reading now as a flat line from when Hearth began recording", () => {
    expect(chartPoints([], 21, at(2), at(10))).toEqual([{ t: at(2), v: 21 }, { t: at(10), v: 21 }]);
  });

  it("joins a single point to the reading now", () => {
    expect(chartPoints([{ t: at(4), v: 20 }], 21, null, at(10))).toEqual([{ t: at(4), v: 20 }, { t: at(10), v: 21 }]);
  });

  it("draws a minute-long line when nothing has been recorded yet", () => {
    expect(chartPoints([], 21, null, at(10))).toEqual([{ t: at(9), v: 21 }, { t: at(10), v: 21 }]);
  });

  it("draws nothing without a reading", () => {
    expect(chartPoints([], null, null, at(10))).toEqual([]);
  });
});
