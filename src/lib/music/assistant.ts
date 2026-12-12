import type { MediaItem } from "@/lib/integrations/types";
import type { SearchType } from "@/lib/spotify/items";

/** A media item as Music Assistant's actions answer with it. */
export interface AssistantItem {
  media_type?: string;
  uri?: string;
  name?: string;
  version?: string | null;
  image?: string | null;
  artists?: { name?: string }[];
}

const KINDS: Record<string, MediaItem["kind"]> = { track: "track", album: "album", artist: "artist", playlist: "playlist", radio: "track" };
export const ASSISTANT_TYPES = ["track", "artist", "album", "playlist"] as const satisfies SearchType[];

/** Only covers on the open web are kept: Music Assistant's own image proxy is often plain http on the home network. */
export function assistantItem(item: AssistantItem): MediaItem[] {
  const kind = item.media_type ? KINDS[item.media_type] : undefined;
  if (!kind || !item.uri || !item.name) return [];
  const artists = (item.artists ?? []).map(artist => artist.name).filter(Boolean).join(", ");
  return [{
    title: item.version ? `${item.name} (${item.version})` : item.name,
    subtitle: kind === "track" || kind === "album" ? artists || null : null,
    kind, media: { id: item.uri, type: item.media_type ?? kind },
    artwork: item.image && /^https:\/\//i.test(item.image) ? item.image : null,
    playable: true, expandable: kind !== "track",
  }];
}

const list = (value: unknown) => Array.isArray(value) ? (value as AssistantItem[]).flatMap(assistantItem) : [];

/** `music_assistant.get_library`'s answer: one page of the library. */
export const assistantLibrary = (response: { items?: unknown } | null | undefined) => list(response?.items);

/** `music_assistant.search`'s answer, by kind as Hearth's search shows it; radio stations play as songs. */
export function assistantSearch(response: Record<string, unknown> | null | undefined): Partial<Record<SearchType, MediaItem[]>> {
  const found = response ?? {};
  return { track: [...list(found.tracks), ...list(found.radio)], artist: list(found.artists), album: list(found.albums), playlist: list(found.playlists) };
}
