type Env = Record<string, string | undefined>;

/**
 * Whether Hearth leaves out what keeps a server function running: the live stream and relayed camera video. On by
 * default on Vercel, where every second a request stays open is billed; `HEARTH_LIGHT` overrides it either way.
 */
export function lightMode(env: Env = process.env) {
  if (env.HEARTH_LIGHT === "true") return true;
  if (env.HEARTH_LIGHT === "false") return false;
  return Boolean(env.VERCEL);
}

/** Light mode as decided when the app was built, set by `next.config.ts` so the server and the browser agree. */
export const LIGHT = process.env.NEXT_PUBLIC_HEARTH_LIGHT === "true";

/** How often a screen in light mode loads the home, and how often a camera shows a new still. */
export const LIGHT_POLL_MS = 10_000;
export const LIGHT_STILL_SECONDS = 30;
/** The shortest any other periodic request may repeat in light mode. */
export const LIGHT_MIN_REFRESH_MS = 30_000;

/** `ms`, stretched to `LIGHT_MIN_REFRESH_MS` in light mode. */
export const lightRefresh = (ms: number) => LIGHT ? Math.max(ms, LIGHT_MIN_REFRESH_MS) : ms;

/** What a route that streams answers in light mode, so an old page gives up instead of holding a connection. */
export const lightRefusal = () => Response.json({ error: "Live streams are off on this Hearth." }, { status: 404 });

/** A Hearth that is only the public site: landing, docs, and demo, with no accounts or dashboards. */
export const siteOnly = (env: Env = process.env) => env.HEARTH_SITE_ONLY === "true";
