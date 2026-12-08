"use client";

import { useSyncExternalStore } from "react";
import { PHONE_QUERY } from "@/lib/phone";

function subscribe(onChange: () => void) {
  const query = matchMedia(PHONE_QUERY);
  query.addEventListener("change", onChange);
  return () => query.removeEventListener("change", onChange);
}

export function usePhone() {
  return useSyncExternalStore(subscribe, () => matchMedia(PHONE_QUERY).matches, () => false);
}
