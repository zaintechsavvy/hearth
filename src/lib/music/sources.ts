import type { Device, MediaPlayerDevice } from "@/lib/devices/types";
import type { IntegrationKind, MediaItem } from "@/lib/integrations/types";

/** Where the library's music comes from: the home's Spotify, Music Assistant in Home Assistant, or a Jellyfin server. */
export type LibrarySource =
  | { kind: "spotify"; id: "spotify"; name: string }
  /** `player` is the Music Assistant player its library is read through; any of its players reads the same library. */
  | { kind: "assistant"; id: string; name: string; integrationId: string; player: string }
  | { kind: "jellyfin"; id: string; name: string; integrationId: string };

/** The folders at the top of a library Hearth lists itself, as Spotify's Albums folder is. */
export const LIBRARY_FOLDERS = { albums: "hearth:albums", artists: "hearth:artists" } as const;

const folder = (id: string, title: string): MediaItem => ({ title, subtitle: null, kind: "other", media: { id, type: "folder" }, artwork: null, playable: false, expandable: true });
export const libraryFolders = () => [folder(LIBRARY_FOLDERS.albums, "Albums"), folder(LIBRARY_FOLDERS.artists, "Artists")];

/** A player Music Assistant runs, by the integration Home Assistant names or by the attribute only its players carry. */
export const isMusicAssistant = (device: MediaPlayerDevice) => device.platform === "music_assistant" || device.platform === "mass" || device.can.queue;

const players = (devices: Device[]) => devices.filter((device): device is MediaPlayerDevice => device.kind === "media_player" && device.available && device.can.play);

/** Every library the home has: Spotify first, then Music Assistant in each Home Assistant that runs it, then each Jellyfin server. */
export function librarySources(devices: Device[], integrations: { id: string; name: string; kind: IntegrationKind }[]): LibrarySource[] {
  const assistants = new Map<string, MediaPlayerDevice>();
  for (const device of players(devices)) if (isMusicAssistant(device) && !assistants.has(device.integrationId)) assistants.set(device.integrationId, device);
  const several = assistants.size > 1;
  return [
    { kind: "spotify", id: "spotify", name: "Spotify" },
    ...[...assistants].map(([integrationId, player]): LibrarySource => ({
      kind: "assistant", id: `assistant:${integrationId}`, integrationId, player: player.id,
      name: several ? `Music Assistant, ${integrations.find(item => item.id === integrationId)?.name ?? "Home Assistant"}` : "Music Assistant",
    })),
    ...integrations.filter(item => item.kind === "jellyfin").map((item): LibrarySource => ({ kind: "jellyfin", id: `jellyfin:${item.id}`, name: item.name, integrationId: item.id })),
  ];
}

/** The routes behind one Jellyfin connection, which check the session and add its token. */
export const jellyfinBase = (integrationId: string) => `/api/music/jellyfin/${encodeURIComponent(integrationId)}`;

/** Where the source's library routes live. */
export function sourceBase(source: LibrarySource) {
  switch (source.kind) {
    case "spotify": return "/api/spotify";
    case "assistant": return `/api/music/assistant/${encodeURIComponent(source.player)}`;
    case "jellyfin": return jellyfinBase(source.integrationId);
  }
}

/** The speakers a source plays on: Music Assistant's own players, or for Jellyfin any speaker that takes an address to play. */
export function sourceSpeakers(source: LibrarySource, devices: Device[]) {
  const speakers = players(devices).filter(device => !device.auxiliary && device.platform !== "spotify");
  return source.kind === "assistant" ? speakers.filter(device => device.integrationId === source.integrationId && isMusicAssistant(device))
    : source.kind === "jellyfin" ? speakers : [];
}

const same = (a: string | null | undefined, b: string | null | undefined) => Boolean(a && b && a.trim().toLowerCase() === b.trim().toLowerCase());

/**
 * Where a pick from the source plays when it is opened from `device`'s player: the player itself when the source can
 * play there, then the source's speaker named like it or like where it plays, which is how Music Assistant mirrors
 * a speaker, then one in its room, then the first.
 */
export function sourceTarget(source: LibrarySource, device: MediaPlayerDevice, devices: Device[]) {
  const speakers = sourceSpeakers(source, devices);
  const names = [device.name, device.sourceName, device.output];
  return speakers.find(speaker => speaker.id === device.id)
    ?? speakers.find(speaker => names.some(name => same(name, speaker.name) || same(name, speaker.sourceName)))
    ?? speakers.find(speaker => same(speaker.room, device.room))
    ?? speakers[0] ?? null;
}
