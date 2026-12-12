import { describe, expect, it } from "vitest";
import { mapHassState } from "@/lib/integrations/home-assistant";
import { groupMembers, groupVolume, groupVolumes } from "./groups";
import type { MediaPlayerDevice } from "./types";

const SONOS = 1 | 4 | 8 | 16 | 32 | 512 | 2048 | 32_768 | 131_072 | 262_144 | 524_288;
const sonos = (entity_id: string, friendly_name: string, volume_level: number | undefined, group_members: string[]) =>
  mapHassState("ha", { entity_id, state: "playing", attributes: { friendly_name, supported_features: SONOS, volume_level, group_members, source_list: ["Line-in", "TV"] } }, "C") as MediaPlayerDevice;

/** A Sonos group led by the living room, with the kitchen in it; the office plays alone, and the patio has no volume. */
const living = sonos("media_player.living_room", "Living room", 0.4, ["media_player.living_room", "media_player.kitchen", "media_player.patio"]);
const kitchen = sonos("media_player.kitchen", "Kitchen", 0.2, ["media_player.living_room", "media_player.kitchen", "media_player.patio"]);
const patio = sonos("media_player.patio", "Patio", undefined, ["media_player.living_room", "media_player.kitchen", "media_player.patio"]);
const office = sonos("media_player.office", "Office", 0.5, ["media_player.office"]);
const home = [living, kitchen, patio, office];

describe("groupMembers", () => {
  it("reads Home Assistant's group_members as the group, leader first", () => {
    expect(living.group).toEqual(["ha:media_player.living_room", "ha:media_player.kitchen", "ha:media_player.patio"]);
    expect(groupMembers(kitchen, home).map(member => member.name)).toEqual(["Living room", "Kitchen", "Patio"]);
  });

  it("is the player alone when it plays by itself, and leaves out members the home does not list", () => {
    expect(office.group).toEqual([]);
    expect(groupMembers(office, home)).toEqual([office]);
    expect(groupMembers(living, [living, kitchen]).map(member => member.name)).toEqual(["Living room", "Kitchen"]);
  });
});

describe("groupVolume", () => {
  it("averages the members that have a volume", () => {
    expect(groupVolume([living, kitchen, patio])).toBe(30);
    expect(groupVolume([patio])).toBeNull();
  });
});

describe("groupVolumes", () => {
  it("scales each member so they keep their balance", () => {
    expect(groupVolumes([living, kitchen, patio], 60)).toEqual([{ id: living.id, value: 80 }, { id: kitchen.id, value: 40 }]);
    expect(groupVolumes([living, kitchen], 15)).toEqual([{ id: living.id, value: 20 }, { id: kitchen.id, value: 10 }]);
  });

  it("stops each member at full volume and leaves out members already there", () => {
    expect(groupVolumes([living, kitchen], 90)).toEqual([{ id: living.id, value: 100 }, { id: kitchen.id, value: 60 }]);
    expect(groupVolumes([living, office], 45)).toEqual([]);
  });

  it("moves a silent group together", () => {
    const quiet = [{ ...living, volume: 0 }, { ...kitchen, volume: 0 }];
    expect(groupVolumes(quiet, 25)).toEqual([{ id: living.id, value: 25 }, { id: kitchen.id, value: 25 }]);
  });
});
