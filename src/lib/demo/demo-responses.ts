import type { History } from "@/lib/history";
import { DEMO_VACUUM_AREAS, demoHistory, demoQueue } from "@/lib/integrations/demo-simulation";
import type { Agenda } from "@/lib/widgets/calendar";
import type { Reminder } from "@/lib/widgets/reminders";
import type { Forecast } from "@/lib/widgets/weather";
import type { DemoHome } from "./demo-home";

const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const RANGE_MS: Record<string, number> = { "24h": DAY, "7d": 7 * DAY, "30d": 30 * DAY };
/** A week of early winter: [high, low, WMO weather code, chance of rain]. */
const WEEK: [number, number, number, number][] = [[3, -2, 2, 10], [1, -4, 3, 20], [-1, -6, 71, 60], [2, -3, 2, 10], [4, -1, 0, 0], [5, 0, 3, 30], [2, -2, 61, 70]];

const pad = (value: number) => String(value).padStart(2, "0");
const localDate = (date: Date) => `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
const localHour = (date: Date) => `${localDate(date)}T${pad(date.getHours())}:00`;

export function demoForecast(now: number): Forecast {
  const at = new Date(now);
  const [high, low, code] = WEEK[0];
  const temperatureAt = (time: Date) => Math.round((low + (high - low) * Math.max(0, Math.sin((time.getHours() - 7) / 14 * Math.PI))) * 10) / 10;
  const day = at.getHours() >= 7 && at.getHours() < 17;
  return {
    timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
    current: { temperature: temperatureAt(at), feelsLike: temperatureAt(at) - 3, humidity: 72, wind: 14, code, day, time: localHour(at) },
    hourly: Array.from({ length: 12 }, (_, index) => {
      const time = new Date(now + index * HOUR);
      return { time: localHour(time), temperature: temperatureAt(time), code };
    }),
    daily: WEEK.map(([high, low, code, rain], index) => ({ date: localDate(new Date(now + index * DAY)), high, low, code, rain })),
  };
}

export function demoAgenda(now: number): Agenda {
  const day = (offset: number, hour: number, minute = 0) => {
    const date = new Date(now + offset * DAY);
    date.setHours(hour, minute, 0, 0);
    return date.toISOString();
  };
  const event = (id: string, calendarId: string, title: string, offset: number, hour: number, minutes: number) =>
    ({ id, calendarId, title, start: day(offset, hour), end: day(offset, hour, minutes), allDay: false, location: null });
  return {
    calendars: [{ id: "family", name: "Family", color: "amber" }, { id: "work", name: "Work", color: "blue" }],
    events: [
      { id: "bins", calendarId: "family", title: "Recycling day", start: localDate(new Date(now)), end: localDate(new Date(now + DAY)), allDay: true, location: null },
      event("standup", "work", "Design review", 0, 15, 45),
      event("dinner", "family", "Dinner with Priya", 0, 19, 120),
      event("dentist", "family", "Dentist", 1, 9, 60),
      event("swim", "family", "Swim lessons", 2, 17, 45),
    ],
    errors: [],
  };
}

export function demoReminders(now: number): Reminder[] {
  return [
    { id: "filter", title: "Change the furnace filter", dueAt: new Date(now + 2 * DAY).toISOString(), doneAt: null },
    { id: "plants", title: "Water the plants", dueAt: null, doneAt: null },
    { id: "parcel", title: "Pick up the parcel", dueAt: null, doneAt: new Date(now - 3 * HOUR).toISOString() },
  ];
}

const CITIES = [
  ["Toronto", "Ontario, Canada", 43.65, -79.38], ["Vancouver", "British Columbia, Canada", 49.28, -123.12], ["Montreal", "Quebec, Canada", 45.5, -73.57],
  ["New York", "New York, United States", 40.71, -74.01], ["San Francisco", "California, United States", 37.77, -122.42], ["Chicago", "Illinois, United States", 41.88, -87.63],
  ["London", "England, United Kingdom", 51.51, -0.13], ["Paris", "France", 48.86, 2.35], ["Berlin", "Germany", 52.52, 13.41],
  ["Tokyo", "Japan", 35.68, 139.69], ["Sydney", "New South Wales, Australia", -33.87, 151.21], ["Dubai", "United Arab Emirates", 25.2, 55.27],
] as const;

/** The demo's city search: a few well-known cities, since searching for real needs an account. */
export const demoPlaces = (query: string) => CITIES
  .filter(([name]) => name.toLowerCase().startsWith(query.trim().toLowerCase()))
  .map(([name, region, latitude, longitude]) => ({ name, region, latitude, longitude }));

function history(home: DemoHome, deviceId: string, range: string, now: number): History | null {
  const device = home.read().devices.find(item => item.id === deviceId);
  const points = demoHistory(device, new Date(now - (RANGE_MS[range] ?? DAY)), new Date(now));
  if (!points) return null;
  const values = points.map(point => point.v);
  return {
    points,
    min: Math.min(...values),
    max: Math.max(...values),
    average: Math.round(values.reduce((sum, value) => sum + value, 0) / values.length * 10) / 10,
    sources: ["integration"],
    since: null,
  };
}

/**
 * What the demo answers in place of an API a tile reads with SWR, or undefined for one it has no answer to. Every
 * answer comes from the browser, so the signed-out demo never reaches a route that needs a session.
 */
export function demoResponse(key: string, home: DemoHome, now = Date.now()): unknown {
  const url = new URL(key, "http://demo.invalid");
  const path = url.pathname;
  if (path === "/api/weather") return demoForecast(now);
  if (path === "/api/calendar") return demoAgenda(now);
  if (path === "/api/reminders") return demoReminders(now);
  if (path === "/api/activity") return { entries: home.recent() };
  const device = /^\/api\/devices\/([^/]+)\/(history|todo|vacuum-areas|media)$/.exec(path);
  if (!device) return undefined;
  const id = decodeURIComponent(device[1]);
  switch (device[2]) {
    case "history": return history(home, id, url.searchParams.get("range") ?? "24h", now) ?? undefined;
    case "todo": return home.todoItems(id);
    case "vacuum-areas": return DEMO_VACUUM_AREAS;
    case "media": return demoQueue(home.read().devices.find(item => item.id === id));
  }
}
