import "server-only";
import { unseal } from "@/lib/crypto";
import type { integration } from "@/lib/db/schema";
import { DemoProvider } from "./demo";
import { FrigateProvider } from "./frigate/provider";
import { HomeAssistantProvider } from "./home-assistant";
import { JellyfinProvider } from "./jellyfin";
import { MatterProvider } from "./matter/provider";
import type { IntegrationConfig, Provider } from "./types";

export type IntegrationRow = typeof integration.$inferSelect;

export function createProvider(row: IntegrationRow): Provider {
  const config = unseal<IntegrationConfig>(row.config);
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
  const config = unseal<IntegrationConfig>(row.config);
  return { address: config.kind === "demo" ? null : config.url };
}
