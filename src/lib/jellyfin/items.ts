import type { MediaItem } from "@/lib/integrations/types";
import type { SearchResult, SearchType } from "@/lib/spotify/items";
import { jellyfinBase, libraryFolders } from "@/lib/music/sources";
import { topResult } from "@/lib/spotify/items";

/** The fields Hearth asks Jellyfin for on each item. */
export interface JellyfinItem {
  Id: string;
  Name?: string;
  Type?: string;
  MediaType?: string;
  AlbumArtist?: string;
  Artists?: string[];
  ImageTags?: { Primary?: string };
  AlbumId?: string;
  AlbumPrimaryImageTag?: string;
  RunTimeTicks?: number;
  ProductionYear?: number;
}

export interface JellyfinUser {
  Id: string;
  Name?: string;
  Policy?: { IsAdministrator?: boolean; IsDisabled?: boolean };
}

const KINDS: Record<string, Exclude<MediaItem["kind"], "other">> = { Audio: "track", MusicAlbum: "album", MusicArtist: "artist", Playlist: "playlist" };
const TICKS = 10_000_000;

/** A Jellyfin item as Hearth lists music, with its cover through Hearth's own route; a song without one borrows its album's. */
export function jellyfinItem(integrationId: string, item: JellyfinItem): MediaItem[] {
  const kind = item.Type ? KINDS[item.Type] : undefined;
  if (!kind || !item.Id || !item.Name || (kind === "playlist" && item.MediaType === "Video")) return [];
  const image = item.ImageTags?.Primary ? { id: item.Id, tag: item.ImageTags.Primary } : item.AlbumId && item.AlbumPrimaryImageTag ? { id: item.AlbumId, tag: item.AlbumPrimaryImageTag } : null;
  const subtitle = kind === "track" ? (item.Artists?.length ? item.Artists.join(", ") : item.AlbumArtist ?? null)
    : kind === "album" ? item.AlbumArtist ?? item.Artists?.[0] ?? null : null;
  return [{
    title: item.Name, subtitle, kind, media: { id: item.Id, type: kind },
    artwork: image ? `${jellyfinBase(integrationId)}/image/${encodeURIComponent(image.id)}?${new URLSearchParams({ tag: image.tag })}` : null,
    playable: true, expandable: kind !== "track",
    ...(kind === "track" ? { duration: item.RunTimeTicks ? Math.round(item.RunTimeTicks / TICKS) : null } : {}),
  }];
}

export const jellyfinItems = (integrationId: string, items: JellyfinItem[] | undefined) => (items ?? []).flatMap(item => jellyfinItem(integrationId, item));

/** The top of the library: the Albums and Artists folders, then the playlists. */
export function jellyfinRoot(integrationId: string, playlists: JellyfinItem[]): { title: string; items: MediaItem[] } {
  return { title: "Jellyfin", items: [...libraryFolders(), ...jellyfinItems(integrationId, playlists)] };
}

/** Search results by kind, with the best match on top as Spotify's search puts it. */
export function jellyfinSearch(query: string, integrationId: string, found: Partial<Record<SearchType, JellyfinItem[]>>): SearchResult {
  const sections = Object.fromEntries(Object.entries(found).map(([type, items]) => [type, jellyfinItems(integrationId, items)])) as SearchResult["sections"];
  return { top: topResult(query, sections), sections, next: {} };
}

/** Whom an API key reads the library as: the first administrator still enabled, or the first user. */
export function libraryUser(users: JellyfinUser[]) {
  const enabled = users.filter(user => !user.Policy?.IsDisabled);
  return enabled.find(user => user.Policy?.IsAdministrator) ?? enabled[0] ?? null;
}

/** Fisher-Yates, with `random` for tests. */
export function shuffled<T>(items: T[], random = Math.random) {
  const copy = [...items];
  for (let index = copy.length - 1; index > 0; index--) {
    const other = Math.floor(random() * (index + 1));
    [copy[index], copy[other]] = [copy[other], copy[index]];
  }
  return copy;
}
