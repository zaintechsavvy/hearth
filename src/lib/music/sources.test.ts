import { describe, expect, it } from "vitest";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import { mapHassState } from "@/lib/integrations/home-assistant";
import { librarySources, sourceBase, sourceSpeakers, sourceTarget } from "./sources";

const player = (entity_id: string, friendly_name: string, attributes: Record<string, unknown> = {}, extra: Partial<MediaPlayerDevice> = {}) =>
  ({ ...mapHassState("ha", { entity_id, state: "idle", attributes: { friendly_name, supported_features: 512 | 4 | 524_288, volume_level: 0.3, ...attributes } }, "C") as MediaPlayerDevice, ...extra });

/** A Sonos speaker with its Music Assistant twin, a Music Assistant player in the office, a Google speaker, and Spotify itself. */
const sonos = player("media_player.kitchen", "Kitchen", {}, { platform: "sonos", room: "Kitchen" });
const twin = player("media_player.kitchen_2", "Kitchen", { mass_player_type: "player" }, { platform: "music_assistant", room: "Kitchen" });
const office = player("media_player.office_ma", "Office speaker", { mass_player_type: "player" }, { platform: "music_assistant", room: "Office" });
const cast = player("media_player.den", "Den", {}, { platform: "cast", room: "Den" });
const spotify = player("media_player.spotify_alex", "Spotify Alex", {}, { platform: "spotify" });
const devices = [sonos, twin, office, cast, spotify];
const integrations = [{ id: "ha", name: "Home", kind: "home-assistant" as const }, { id: "jf", name: "Jellyfin", kind: "jellyfin" as const }];

describe("librarySources", () => {
  it("lists Spotify, then Music Assistant when Home Assistant runs it, then each Jellyfin server", () => {
    const sources = librarySources(devices, integrations);
    expect(sources.map(source => [source.id, source.name])).toEqual([["spotify", "Spotify"], ["assistant:ha", "Music Assistant"], ["jellyfin:jf", "Jellyfin"]]);
    expect(sources.map(sourceBase)).toEqual(["/api/spotify", "/api/music/assistant/ha%3Amedia_player.kitchen_2", "/api/music/jellyfin/jf"]);
  });

  it("leaves Music Assistant out when no player of its is there", () => {
    expect(librarySources([sonos, cast], integrations.slice(0, 1)).map(source => source.id)).toEqual(["spotify"]);
  });
});

describe("sourceTarget", () => {
  const [, assistant, jellyfin] = librarySources(devices, integrations);

  it("plays Music Assistant on the player's twin, by name, then on one in its room", () => {
    expect(sourceSpeakers(assistant, devices).map(device => device.name)).toEqual(["Kitchen", "Office speaker"]);
    expect(sourceTarget(assistant, sonos, devices)?.id).toBe(twin.id);
    expect(sourceTarget(assistant, { ...cast, room: "Office" }, devices)?.id).toBe(office.id);
  });

  it("plays Jellyfin on the player itself, or for Spotify's account on the speaker it plays on", () => {
    expect(sourceTarget(jellyfin, cast, devices)?.id).toBe(cast.id);
    expect(sourceTarget(jellyfin, { ...spotify, output: "Den" }, devices)?.id).toBe(cast.id);
    expect(sourceSpeakers(jellyfin, devices).map(device => device.name)).not.toContain("Spotify Alex");
  });
});
