"use client";

import { useRef, type CSSProperties } from "react";
import { SWRConfig, type Middleware, type SWRResponse } from "swr";
import { glassClass } from "@/components/glass/glass";
import type { MusicLayout } from "@/lib/dashboard/layout";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import type { MediaItem } from "@/lib/integrations/types";
import type { QueuedTrack } from "@/lib/spotify/playback";
import { useCoverTint } from "./media-hooks";
import { NowPlayingAlbum } from "./now-playing-album";
import { NowPlayingBar } from "./now-playing-bar";
import { NowPlayingUpNext } from "./now-playing-up-next";
import { Player } from "./player";
import { RECENT_KEY, RecentlyPlayed } from "./recently-played";
import { QUEUE_KEY } from "./use-live-player";
import styles from "./media-tile.module.css";

const FACES = { bar: NowPlayingBar, album: NowPlayingAlbum, upnext: NowPlayingUpNext, recent: RecentlyPlayed };
const ARTIST = "Sample Artist";
const cover = (n: number) => `/demo/covers/${n}.svg`;
const queued = (title: string, n: number): QueuedTrack => ({ title, artist: ARTIST, artwork: cover(n), duration: 200, uri: `sample:${n}` });
const played = (title: string, kind: "album" | "playlist", n: number): MediaItem => ({
  title, subtitle: kind === "album" ? ARTIST : "Playlist", kind, media: { id: `sample:${n}`, type: kind }, artwork: cover(n), playable: true, expandable: true,
});
const QUEUE = [queued("Paper Boats", 2), queued("Open Road", 3), queued("Evening Glow", 4)];
const RECENT = [played("Sample Album", "album", 1), played("Weekend Mix", "playlist", 2), played("Quiet Hours", "album", 3), played("Focus", "playlist", 4)];
const SAMPLES: Record<string, unknown> = { [QUEUE_KEY]: { tracks: QUEUE }, [RECENT_KEY]: { items: RECENT, tracks: [] } };

/** Answers every Spotify read with the samples and never asks Spotify, and shows the home as linked to it. */
const sampled: Middleware = useSWRNext => (key, fetcher, config) => {
  const spotify = typeof key === "string" && key.startsWith("/api/spotify/");
  const swr = useSWRNext(spotify ? null : key, fetcher, config) as SWRResponse;
  if (spotify) return { ...swr, data: SAMPLES[key], error: undefined, isLoading: false };
  return key === "/api/home" && swr.data ? { ...swr, data: { ...swr.data, spotifyLinked: true } } : swr;
};

/**
 * A music tile in the tile editor, playing the same made-up track on every template, so a preview never shows what
 * really plays. Its controls look live; the editor renders previews inert, so they never send anything.
 */
export function MediaPreview({ device, layout }: { device: MediaPlayerDevice; layout: MusicLayout }) {
  const opener = useRef<HTMLButtonElement>(null);
  const sample: MediaPlayerDevice = {
    ...device, state: "paused", title: "Morning Light", artist: ARTIST, album: "Sample Album", artwork: cover(1),
    position: 64, positionAt: null, duration: 212, volume: device.volume ?? 40, muted: false, media: { id: "sample:1", type: "music" },
    output: device.platform === "spotify" ? null : device.output,
  };
  const tint = useCoverTint(sample.artwork);
  const send = async () => {};
  const Face = layout === "player" ? null : FACES[layout];
  return (
    <SWRConfig value={{ use: [sampled] }}>
      <div className={`${glassClass("panel")} ${styles.tile}`} data-tinted={tint ? "" : undefined} style={tint ? { "--tint": tint } as CSSProperties : undefined}>
        {Face ? <Face device={sample} send={send} interactive opener={opener} onOpen={() => {}} spotify />
          : <Player device={sample} send={send} interactive view="controls" onView={() => {}} spotify />}
      </div>
    </SWRConfig>
  );
}
