import type { HistoryPoint } from "@/lib/integrations/types";

const MINUTE_MS = 60_000;

/**
 * The integration's points with Hearth's own readings filling the gaps, in time order. A Hearth reading in a minute
 * the integration already has a point for is the same reading taken twice, so the integration's wins.
 */
export function mergeHistory(integration: HistoryPoint[], hearth: HistoryPoint[]): HistoryPoint[] {
  const covered = new Set(integration.map(point => Math.floor(point.t / MINUTE_MS)));
  const seen = new Set<number>();
  return [...integration, ...hearth.filter(point => !covered.has(Math.floor(point.t / MINUTE_MS)))]
    .filter(point => !seen.has(point.t) && Boolean(seen.add(point.t)))
    .sort((a, b) => a.t - b.t);
}

/**
 * What to chart: the points, or with fewer than two, a flat line at the reading now from the earliest point, or from
 * when Hearth began recording, so a new device shows where it is instead of an empty chart.
 */
export function chartPoints(points: HistoryPoint[], current: number | null, since: number | null, now = Date.now()): HistoryPoint[] {
  if (points.length >= 2 || current === null) return points;
  const start = Math.min(points[0]?.t ?? since ?? now - MINUTE_MS, now - MINUTE_MS);
  return [{ t: start, v: points[0]?.v ?? current }, { t: now, v: current }];
}
