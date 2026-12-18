import "server-only";
import { unsealOrNull } from "@/lib/crypto";
import type { integration } from "@/lib/db/schema";
import { DemoProvider } from "./demo";
import { FrigateProvider } from "./frigate/provider";
import { HomeAssistantProvider } from "./home-assistant";
import { JellyfinProvider } from "./jellyfin";
import { MatterProvider } from "./matter/provider";
import { IntegrationError, type IntegrationConfig, type Provider } from "./types";

export type IntegrationRow = typeof integration.$inferSelect;

export const LOCKED_MESSAGE = "Hearth can't read this connection's sign in any more. Connect it again in Settings.";

const locked = (): Provider => {
  const fail = () => Promise.reject(new IntegrationError(LOCKED_MESSAGE));
  return { check: fail, listDevices: fail, execute: fail };
};

export function createProvider(row: IntegrationRow): Provider {
  const config = unsealOrNull<IntegrationConfig>(row.config);
  if (!config) return locked();
  switch (config.kind) {
    case "home-assistant":
      return new HomeAssistantProvider(row.id, config);
    case "matter":
      return new MatterProvider(row.id, config);
    case "frigate":
      return new FrigateProvider(row.id, config);
    case "demo":
      return new DemoProvider(row.id);
    case "jellyfin":
      return new JellyfinProvider(row.id, config);
  }
}

/** The non-secret part of a config, safe to send to the browser. */
export function publicConfig(row: IntegrationRow) {
  const config = unsealOrNull<IntegrationConfig>(row.config);
  return { address: !config || config.kind === "demo" || "supervisor" in config ? null : config.url, locked: !config };
}
