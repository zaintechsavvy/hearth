"use client";

import { ChevronDown, Search, X } from "lucide-react";
import { useState } from "react";
import { useHome } from "@/components/dashboard/use-home";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import type { MediaItem } from "@/lib/integrations/types";
import { LibraryBrowse } from "./library-browse";
import { LibrarySearch } from "./library-search";
import { useDebounced } from "./media-hooks";
import { OutputIcon } from "./output-icon";
import { RecentShelf } from "./recent-shelf";
import { SpotifyPrompt } from "./spotify-prompt";
import { usePlayHere } from "./use-spotify-start";
import { ViewHead } from "./view-head";
import { WakeStatus } from "./wake-status";
import styles from "./media-tile.module.css";

/** The home's Spotify, signed in from Hearth: recent plays, the library, and search. Picks play on this player through Spotify Connect. */
export function LibraryPanel({ device, disabled, onBack, onOutputs }: { device: MediaPlayerDevice; disabled: boolean; onBack?: () => void; onOutputs?: () => void }) {
  const { home } = useHome();
  const [trail, setTrail] = useState<MediaItem[]>([]);
  const [query, setQuery] = useState("");
  const { start, play, cancel, where } = usePlayHere(device);
  const searched = useDebounced(query.trim(), 280);
  const opened = trail.at(-1) ?? null;

  if (!home?.spotifyLinked) {
    return (
      <div className={styles.list}>
        <ViewHead title="Library" onBack={onBack} />
        <SpotifyPrompt />
      </div>
    );
  }

  const open = (item: MediaItem) => setTrail([...trail, item]);

  return (
    <div className={styles.list} data-library>
      <ViewHead title={opened?.title ?? "Library"} onBack={opened ? () => setTrail(trail.slice(0, -1)) : onBack} backLabel={opened ? "Back" : undefined}>
        {onOutputs && (
          <button type="button" className={styles.target} aria-label={`Playing on ${where}. Choose where it plays`} disabled={disabled} onClick={onOutputs}>
            <OutputIcon name={device.output ?? device.name} size={14} />
            <span>{where}</span>
            <ChevronDown size={14} strokeWidth={1.75} aria-hidden="true" />
          </button>
        )}
      </ViewHead>
      {!opened && (
        <label className={styles.search}>
          <Search size={18} strokeWidth={1.75} aria-hidden="true" />
          <input type="search" className={styles.searchInput} value={query} onChange={event => setQuery(event.target.value)} disabled={disabled}
            onKeyDown={event => { if (event.key === "Enter") event.currentTarget.blur(); }}
            placeholder="What do you want to play?" aria-label="Search Spotify" enterKeyHint="search" autoComplete="off" spellCheck={false} />
          {query && <button type="button" className={styles.searchClear} aria-label="Clear the search" onClick={() => setQuery("")}><X size={16} strokeWidth={1.75} aria-hidden="true" /></button>}
        </label>
      )}
      {start && <WakeStatus start={start} onCancel={cancel} />}
      {!opened && query.trim()
        ? <LibrarySearch query={searched} device={device} disabled={disabled} onOpen={open} onPlay={item => void play(item)} />
        : (
          <>
            {!opened && <RecentShelf device={device} disabled={disabled} onOpen={open} onPlay={item => void play(item)} />}
            <LibraryBrowse key={opened?.media.id ?? ""} item={opened} device={device} disabled={disabled} onOpen={open} onPlay={(item, shuffle) => void play(item, shuffle)} />
          </>
        )}
    </div>
  );
}
