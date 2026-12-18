"use client";

import { Music } from "lucide-react";
import { useEffect, useState } from "react";
import useSWR, { mutate as revalidate } from "swr";
import { lightRefresh } from "@/lib/light-mode";
import type { QueuedTrack } from "@/lib/spotify/playback";
import { CoverArt } from "./cover-art";
import { fetchJson, type FaceProps, type Track } from "./media-hooks";
import { Timeline } from "./timeline";
import { TrackText } from "./track-text";
import { Transport } from "./transport";
import { QUEUE_KEY, skipAhead } from "./use-live-player";
import { PLAYBACK_KEY } from "./use-now-playing";
import { useSeekTaps } from "./use-seek-taps";
import { VolumeControl } from "./volume-control";
import styles from "./media-tile.module.css";

interface Upcoming { key: string; title: string; artist: string | null; artwork: string | null }

/** Now playing beside what plays after it: Spotify's queue while Spotify plays here, otherwise the player's own next song. */
export function NowPlayingUpNext({ device, send, interactive, opener, onOpen, spotify }: FaceProps) {
  const seek = useSeekTaps(device, send);
  const disabled = !interactive;
  return (
    <div className={styles.face} data-face="upnext">
      <button ref={opener} type="button" className={styles.tap} aria-label={`Open ${device.name}`} aria-expanded={false} disabled={disabled} onClick={onOpen} />
      <div className={styles.upNow}>
        <div className={styles.upHead}>
          <CoverArt device={device} />
          <TrackText device={device} />
        </div>
        <Timeline device={device} send={send} disabled={disabled} />
        <Transport device={device} send={send} disabled={disabled} size="mini" morph onSkip={seek.seekable ? seek.skip : undefined} />
      </div>
      <div className={styles.upList}>
        <span className={styles.groupLabel}>Up next</span>
        <UpcomingRows device={device} send={send} disabled={disabled} spotify={spotify} />
        {device.can.volume && <VolumeControl device={device} send={send} disabled={disabled} />}
      </div>
    </div>
  );
}

function UpcomingRows({ device, send, disabled, spotify }: Pick<FaceProps, "device" | "send" | "spotify"> & { disabled: boolean }) {
  const [skipping, setSkipping] = useState(false);
  const queue = useSWR<{ tracks?: QueuedTrack[]; reconnect?: true }>(spotify ? QUEUE_KEY : null, fetchJson, { refreshInterval: lightRefresh(15_000), keepPreviousData: true });
  const local = useSWR<{ next: Track | null }>(!spotify && device.can.queue ? `/api/devices/${encodeURIComponent(device.id)}/media?title=${encodeURIComponent(device.title ?? "")}&queue=1` : null, fetchJson, { refreshInterval: 30_000 });
  const { mutate } = queue;
  const playing = device.media?.id;
  useEffect(() => { if (playing) void mutate(); }, [playing, mutate]);

  const rows: Upcoming[] = spotify
    ? (queue.data?.tracks ?? []).slice(0, 3).map((song, index) => ({ key: `${index}:${song.uri}`, title: song.title, artist: song.artist, artwork: song.artwork }))
    : local.data?.next ? [{ key: "next", title: local.data.next.title, artist: local.data.next.artist, artwork: null }] : [];
  const loading = spotify ? queue.data === undefined : device.can.queue && local.data === undefined;

  const skip = async (index: number) => {
    if (!spotify) return send({ type: "media", action: "next" });
    setSkipping(true);
    try {
      await skipAhead(index + 1);
      await mutate(current => current?.tracks ? { tracks: current.tracks.slice(index + 1) } : current, { revalidate: false });
    } catch {
      // The rows stay as they were; Spotify's next reading shows whatever did happen.
    } finally {
      setSkipping(false);
      void revalidate(PLAYBACK_KEY);
      setTimeout(() => void mutate(), 800);
    }
  };

  if (!rows.length) {
    return <p className={styles.upNote}>{loading ? "Asking what plays next…" : queue.data?.reconnect ? "Connect Spotify again in Settings to see what plays next." : device.title ? "Nothing is queued after this." : "Play something to see what follows."}</p>;
  }
  return (
    <ol className={styles.upRows}>
      {rows.map((row, index) => (
        <li key={row.key}>
          <button type="button" className={styles.upRow} aria-label={`Play ${row.title}${row.artist ? ` by ${row.artist}` : ""}`} disabled={disabled || skipping} onClick={() => void skip(index)}>
            <span className={styles.upArt} aria-hidden="true">
              {/* eslint-disable-next-line @next/next/no-img-element -- covers come from the music service as they are */}
              {row.artwork ? <img src={row.artwork} alt="" referrerPolicy="no-referrer" loading="lazy" /> : <Music size={14} strokeWidth={1.75} />}
            </span>
            <span className={styles.upText}>
              <span className={styles.upTitle}>{row.title}</span>
              {row.artist && <span className={styles.upBy}>{row.artist}</span>}
            </span>
          </button>
        </li>
      ))}
    </ol>
  );
}
