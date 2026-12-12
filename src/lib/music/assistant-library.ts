import "server-only";
import { IntegrationError, type MediaItem, type Provider } from "@/lib/integrations/types";
import { topResult, type SearchResult, type SearchType } from "@/lib/spotify/items";
import { LIBRARY_FOLDERS, libraryFolders } from "./sources";

/** One level of Music Assistant's library: its folders and playlists at the top, a folder's items, or what an album, artist, or playlist holds. */
export async function browseAssistant(provider: Provider, nativeId: string, media: { id: string; type: string } | null): Promise<{ title: string; items: MediaItem[]; note?: string }> {
  if (!provider.assistantLibrary || !provider.browseMedia) throw new IntegrationError("That player is not one of Music Assistant's.");
  if (!media) return { title: "Music Assistant", items: [...libraryFolders(), ...await provider.assistantLibrary(nativeId, "playlist")] };
  if (media.id === LIBRARY_FOLDERS.albums) return { title: "Albums", items: await provider.assistantLibrary(nativeId, "album"), note: "No albums in Music Assistant's library yet." };
  if (media.id === LIBRARY_FOLDERS.artists) return { title: "Artists", items: await provider.assistantLibrary(nativeId, "artist"), note: "No artists in Music Assistant's library yet." };
  return provider.browseMedia(nativeId, media);
}

/** Every kind at once, or one kind with `type`. */
export async function searchAssistant(provider: Provider, nativeId: string, query: string, type: SearchType | null): Promise<SearchResult> {
  if (!provider.assistantSearch) throw new IntegrationError("That player is not one of Music Assistant's.");
  const found = await provider.assistantSearch(nativeId, query);
  const sections = type ? { [type]: found[type] ?? [] } : found;
  return { top: type ? null : topResult(query, sections), sections, next: {} };
}
