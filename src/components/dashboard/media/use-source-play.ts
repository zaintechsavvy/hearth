"use client";

import { useState } from "react";
import { useHome } from "@/components/dashboard/use-home";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import type { MediaItem } from "@/lib/integrations/types";
import { sourceBase, type LibrarySource } from "@/lib/music/sources";

/**
 * Plays a pick from Music Assistant or Jellyfin on `target`. Music Assistant's player takes the pick as it is;
 * Jellyfin's songs go through Hearth, which says when a speaker that cannot queue plays only the first.
 */
export function useSourcePlay(source: LibrarySource, target: MediaPlayerDevice | null) {
  const { send } = useHome();
  const [busy, setBusy] = useState(false);
  const [note, setNote] = useState<string | null>(null);

  const play = async (item: MediaItem, shuffle = false) => {
    if (!target) return;
    setBusy(true);
    setNote(null);
    try {
      if (source.kind === "jellyfin") {
        const response = await fetch(`${sourceBase(source)}/play`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ media: item.media, device: target.id, shuffle }) });
        const answer = await response.json().catch(() => null);
        if (!response.ok) throw new Error(typeof answer?.error === "string" ? answer.error : "");
        if (answer?.playing < answer?.total) setNote(`${target.name} cannot queue songs, so only the first one plays.`);
      } else {
        if (target.can.shuffle && Boolean(target.shuffle) !== shuffle) await send(target, { type: "shuffle", on: shuffle });
        await send(target, { type: "playMedia", id: item.media.id, mediaType: item.media.type });
      }
    } catch (error) {
      setNote((error as Error).message || `${target.name} did not start that. Try again in a moment.`);
    } finally {
      setBusy(false);
    }
  };

  return { play, busy, note };
}
