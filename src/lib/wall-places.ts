import type { Place } from "@/lib/dashboard/places";

/**
 * The dashboard's places, shared with the wall tablet's menu so the menu can switch between them. The dashboard
 * publishes what it shows; the menu asks for a place by its key, which the dashboard takes up as soon as it is on screen.
 */
export interface WallPlaces {
  places: Place[];
  current: string | null;
  wanted: string | null;
}

let state: WallPlaces = { places: [], current: null, wanted: null };
const listeners = new Set<() => void>();
const emit = () => { for (const listener of listeners) listener(); };

export const wallPlaces = () => state;
export function subscribeWallPlaces(listener: () => void) {
  listeners.add(listener);
  return () => { listeners.delete(listener); };
}

export function publishWallPlaces(places: Place[], current: string) {
  const same = state.current === current && state.places.length === places.length
    && state.places.every((place, index) => place.kind === places[index].kind && place.id === places[index].id && place.name === places[index].name);
  if (same) return;
  state = { ...state, places, current };
  emit();
}

export function wantWallPlace(key: string) {
  state = { ...state, wanted: key };
  emit();
}

export function takeWantedPlace() {
  const wanted = state.wanted;
  if (wanted !== null) state = { ...state, wanted: null };
  return wanted;
}
