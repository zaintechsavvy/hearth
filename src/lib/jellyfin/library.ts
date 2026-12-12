import "server-only";
import { and, eq } from "drizzle-orm";
import { unseal } from "@/lib/crypto";
import { db } from "@/lib/db";
import { integration } from "@/lib/db/schema";
import { JellyfinProvider } from "@/lib/integrations/jellyfin";
import { IntegrationError, type IntegrationConfig, type MediaItem } from "@/lib/integrations/types";
import type { SearchResult, SearchType } from "@/lib/spotify/items";
import { LIBRARY_FOLDERS as FOLDERS } from "@/lib/music/sources";
import { jellyfinItems, jellyfinRoot, jellyfinSearch, shuffled, type JellyfinItem } from "./items";

/** The most songs a pick queues on a speaker, which takes one Home Assistant call each. */
export const QUEUE_LIMIT = 100;

const providerOf = (row: typeof integration.$inferSelect | undefined) => {
  const config = row && unseal<IntegrationConfig>(row.config);
  return row && config?.kind === "jellyfin" ? new JellyfinProvider(row.id, config) : null;
};

/** One of the home's Jellyfin connections. */
export async function jellyfinOf(homeId: string, integrationId: string) {
  return providerOf(await db.query.integration.findFirst({ where: and(eq(integration.id, integrationId), eq(integration.userId, homeId)) }));
}

/** A Jellyfin connection found by its id alone, for a speaker holding a signed link and no session. */
export async function jellyfinById(integrationId: string) {
  return providerOf(await db.query.integration.findFirst({ where: eq(integration.id, integrationId) }));
}

const SORTED = { SortBy: "SortName" };

/** One level of the library: the top when `media` is null, a folder, or what is inside an album, artist, or playlist. */
export async function browseJellyfin(jellyfin: JellyfinProvider, media: { id: string; type: string } | null): Promise<{ title: string; items: MediaItem[]; note?: string }> {
  const id = jellyfin.integrationId;
  if (!media) return jellyfinRoot(id, await jellyfin.items({ IncludeItemTypes: "Playlist", ...SORTED }));
  if (media.id === FOLDERS.albums) return { title: "Albums", items: jellyfinItems(id, await jellyfin.items({ IncludeItemTypes: "MusicAlbum", ...SORTED })), note: "No albums in this Jellyfin library yet." };
  if (media.id === FOLDERS.artists) return { title: "Artists", items: jellyfinItems(id, await jellyfin.artists()), note: "No artists in this Jellyfin library yet." };
  const [item, children] = await Promise.all([jellyfin.item(media.id), childrenOf(jellyfin, media)]);
  return { title: item.Name ?? "", items: jellyfinItems(id, children) };
}

function childrenOf(jellyfin: JellyfinProvider, media: { id: string; type: string }): Promise<JellyfinItem[]> {
  switch (media.type) {
    case "album": return jellyfin.items({ ParentId: media.id, IncludeItemTypes: "Audio", SortBy: "ParentIndexNumber,IndexNumber,SortName" });
    case "artist": return jellyfin.items({ AlbumArtistIds: media.id, IncludeItemTypes: "MusicAlbum", SortBy: "ProductionYear,SortName", SortOrder: "Descending" });
    case "playlist": return jellyfin.playlistItems(media.id);
    default: throw new IntegrationError("Jellyfin cannot open that.");
  }
}

const SEARCHED: Record<SearchType, string> = { track: "Audio", album: "MusicAlbum", playlist: "Playlist", artist: "MusicArtist" };

/** Every kind at once, or one kind with `type`. */
export async function searchJellyfin(jellyfin: JellyfinProvider, query: string, type: SearchType | null): Promise<SearchResult> {
  const types = type ? [type] : (Object.keys(SEARCHED) as SearchType[]);
  const found = await Promise.all(types.map(async kind => [kind, kind === "artist"
    ? await jellyfin.artists({ searchTerm: query, Limit: type ? "60" : "12" })
    : await jellyfin.items({ searchTerm: query, IncludeItemTypes: SEARCHED[kind], Limit: type ? "60" : "12" })] as const));
  return jellyfinSearch(query, jellyfin.integrationId, Object.fromEntries(found));
}

/** The songs a pick plays, in order: a song, or an album's, playlist's, or artist's songs. */
export async function jellyfinTracks(jellyfin: JellyfinProvider, media: { id: string; type: string }, shuffle: boolean) {
  const tracks = media.type === "track" ? [media.id]
    : media.type === "artist" ? (await jellyfin.items({ ArtistIds: media.id, IncludeItemTypes: "Audio", SortBy: "Album,ParentIndexNumber,IndexNumber" })).map(item => item.Id)
    : (await childrenOf(jellyfin, media)).filter(item => item.Type === "Audio").map(item => item.Id);
  if (!tracks.length) throw new IntegrationError("There are no songs in there to play.");
  return (shuffle ? shuffled(tracks) : tracks).slice(0, QUEUE_LIMIT);
}
