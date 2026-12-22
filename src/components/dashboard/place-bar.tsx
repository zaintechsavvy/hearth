"use client";

import { useEffect, useRef } from "react";
import { placeKey, type Place } from "@/lib/dashboard/places";
import styles from "./place-bar.module.css";

interface PlaceBarProps {
  places: Place[];
  current: string;
  onSelect: (place: Place) => void;
}

/**
 * The dashboard's places as one row of chips under the greeting: the pages, then the rooms a little apart. The row
 * scrolls sideways when they do not fit, keeping the chosen one in view, and fades the edge that has more past it.
 */
export function PlaceBar({ places, current, onSelect }: PlaceBarProps) {
  const row = useRef<HTMLElement>(null);
  const settled = useRef(false);

  useEffect(() => {
    const element = row.current;
    if (!element) return;
    const edges = () => {
      element.toggleAttribute("data-before", element.scrollLeft > 1);
      element.toggleAttribute("data-after", element.scrollLeft + element.clientWidth < element.scrollWidth - 1);
    };
    edges();
    element.addEventListener("scroll", edges, { passive: true });
    const observer = new ResizeObserver(edges);
    observer.observe(element);
    return () => {
      element.removeEventListener("scroll", edges);
      observer.disconnect();
    };
  }, []);

  useEffect(() => {
    const element = row.current;
    const chip = element?.querySelector<HTMLElement>(`[data-key="${CSS.escape(current)}"]`);
    if (!element || !chip) return;
    const smooth = settled.current && !matchMedia("(prefers-reduced-motion: reduce)").matches;
    settled.current = true;
    element.scrollTo({ left: chip.offsetLeft - (element.clientWidth - chip.offsetWidth) / 2, behavior: smooth ? "smooth" : "auto" });
  }, [current, places.length]);

  return (
    <nav ref={row} className={styles.row} aria-label="Places" data-wall-hide data-keep-editing>
      {places.map((place, index) => {
        const key = placeKey(place);
        const selected = key === current;
        return (
          <button key={key} type="button" className={styles.chip} data-key={key} aria-current={selected || undefined}
            data-group-start={index > 0 && place.kind !== places[index - 1].kind || undefined} onClick={() => !selected && onSelect(place)}>
            {place.name}
          </button>
        );
      })}
    </nav>
  );
}
