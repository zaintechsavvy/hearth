import { IntegrationError } from "./types";

type Env = Record<string, string | undefined>;

/** Home Assistant's API as the Supervisor proxies it to an add-on that asks for `homeassistant_api`. */
export const SUPERVISOR_URL = "http://supervisor/core";

export const SUPERVISOR_NAME = "Home Assistant";

/** The Supervisor connection's id, one per home, which is how it is told apart from a Home Assistant reached by address. */
export const supervisorConnectionId = (homeId: string) => `supervisor-${homeId}`;
export const isSupervisorConnection = (id: string) => id.startsWith("supervisor-");

/** The add-on's Supervisor token, read when it is used so it is never stored. */
export function supervisorToken(env: Env = process.env) {
  const token = env.SUPERVISOR_TOKEN;
  if (!token) throw new IntegrationError("Hearth no longer runs as a Home Assistant add-on, so it can't reach this Home Assistant. Remove it and connect Home Assistant by its address.");
  return token;
}

/** Whether to connect the Home Assistant Hearth runs inside: only as an add-on, and only for a home with no Home Assistant yet. */
export const needsSupervisorConnection = (kinds: string[], env: Env = process.env) => Boolean(env.SUPERVISOR_TOKEN) && !kinds.includes("home-assistant");
