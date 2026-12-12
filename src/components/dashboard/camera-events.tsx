"use client";

import { ChevronLeft, ImageOff } from "lucide-react";
import { useEffect, useState } from "react";
import { TextShimmer } from "@/components/arc/text-shimmer/text-shimmer";
import { glassSheetClass } from "@/components/glass/glass";
import { EVENT_GROUPS, eventMediaPath, type CameraEvent, type EventGroup } from "@/lib/cameras/camera-events";
import type { CameraDevice } from "@/lib/devices/types";
import { settingName } from "./option-chips";
import styles from "./camera-events.module.css";

const REFRESH_MS = 30_000;

function when(iso: string) {
  const date = new Date(iso);
  const time = date.toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" });
  return date.toDateString() === new Date().toDateString() ? time : `${date.toLocaleDateString(undefined, { weekday: "short", month: "short", day: "numeric" })}, ${time}`;
}

const title = (event: CameraEvent) => event.subLabel ? `${settingName(event.label)}: ${event.subLabel}` : settingName(event.label);

/** What a camera detected recently, filtered by kind, with each detection's clip or snapshot a tap away. */
export function CameraEvents({ camera }: { camera: CameraDevice }) {
  const [groups, setGroups] = useState<EventGroup[]>([]);
  const [events, setEvents] = useState<CameraEvent[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [open, setOpen] = useState<CameraEvent | null>(null);

  useEffect(() => {
    const controller = new AbortController();
    const load = async () => {
      try {
        const response = await fetch(`/api/devices/${encodeURIComponent(camera.id)}/camera/events?${new URLSearchParams({ labels: groups.join(",") })}`, { signal: controller.signal });
        const body = await response.json() as { events?: CameraEvent[]; error?: string };
        if (!response.ok || !body.events) throw new Error(body.error ?? "Could not load events.");
        setEvents(body.events);
        setError(null);
      } catch (caught) {
        if (!controller.signal.aborted) setError(caught instanceof Error ? caught.message : "Could not load events.");
      }
    };
    void load();
    const timer = setInterval(() => { if (!document.hidden) void load(); }, REFRESH_MS);
    return () => {
      controller.abort();
      clearInterval(timer);
    };
  }, [camera.id, groups]);

  const toggle = (group: EventGroup) => {
    setEvents(null);
    setGroups(current => current.includes(group) ? current.filter(item => item !== group) : [...current, group]);
  };

  return (
    <aside className={`${glassSheetClass} ${styles.panel}`} aria-label={`Events from ${camera.name}`}>
      {open ? (
        <div className={styles.viewer}>
          <button type="button" className={styles.back} onClick={() => setOpen(null)}>
            <ChevronLeft size={16} strokeWidth={1.75} aria-hidden="true" /> Events
          </button>
          {open.clip ? (
            <video key={open.id} className={styles.clip} src={eventMediaPath(camera.id, open.id, "clip.mp4")} controls autoPlay playsInline
              poster={open.snapshot ? eventMediaPath(camera.id, open.id, "snapshot.jpg") : undefined} aria-label={`${title(open)} at ${camera.name}`} />
          ) : (
            // eslint-disable-next-line @next/next/no-img-element -- an authenticated snapshot relayed by Hearth
            <img className={styles.clip} src={eventMediaPath(camera.id, open.id, open.snapshot ? "snapshot.jpg" : "thumbnail.jpg")} alt={`${title(open)} at ${camera.name}`} />
          )}
          <p className={styles.viewerTitle}>{title(open)}</p>
          <p className={styles.meta}>{[open.camera, when(open.start), ...open.zones.map(settingName)].join(" · ")}</p>
        </div>
      ) : (
        <>
          <div className={styles.header}>
            <h3 className={styles.heading}>Events</h3>
            <div className={styles.chips} role="group" aria-label="Show only">
              {EVENT_GROUPS.map(group => (
                <button key={group.value} type="button" className={styles.chip} aria-pressed={groups.includes(group.value)} onClick={() => toggle(group.value)}>{group.label}</button>
              ))}
            </div>
          </div>
          {error && <p className={styles.empty}>{error}</p>}
          {!error && events === null && <p className={styles.empty}><TextShimmer>Loading events</TextShimmer></p>}
          {!error && events?.length === 0 && <p className={styles.empty}>{groups.length ? "Nothing like that detected recently." : "Nothing detected recently."}</p>}
          {!error && events && events.length > 0 && (
            <ul className={styles.list}>
              {events.map(event => (
                <li key={event.id}>
                  <button type="button" className={styles.row} onClick={() => setOpen(event)} aria-label={`${title(event)}, ${when(event.start)}${event.clip ? ", play the clip" : ""}`}>
                    <Thumbnail src={eventMediaPath(camera.id, event.id, event.snapshot ? "snapshot.jpg" : "thumbnail.jpg") + (event.snapshot ? "?height=180" : "")} />
                    <span className={styles.text}>
                      <span className={styles.label}>{title(event)}</span>
                      <span className={styles.meta}>{event.camera} · {event.end === null ? "Now" : when(event.start)}</span>
                    </span>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </>
      )}
    </aside>
  );
}

function Thumbnail({ src }: { src: string }) {
  const [failed, setFailed] = useState(false);
  if (failed) return <span className={styles.thumb}><ImageOff size={16} strokeWidth={1.75} aria-hidden="true" /></span>;
  // eslint-disable-next-line @next/next/no-img-element -- an authenticated snapshot relayed by Hearth
  return <img className={styles.thumb} src={src} alt="" loading="lazy" onError={() => setFailed(true)} />;
}
