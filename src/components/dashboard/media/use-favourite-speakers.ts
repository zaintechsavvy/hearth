"use client";

import { useHome } from "@/components/dashboard/use-home";
import { isFavourite } from "@/lib/devices/speakers";
import { itemsOf } from "@/lib/widgets/items";

/** The speakers this person starred, by name, and a way to star or unstar one. */
export function useFavouriteSpeakers() {
  const { home, saveItem, removeItem } = useHome();
  const saved = itemsOf(home?.widgets ?? [], "speaker");
  const names = saved.map(item => item.data.name);
  const toggle = (name: string) => {
    const item = saved.find(entry => isFavourite([entry.data.name], name));
    return item ? removeItem(item.id) : saveItem("speaker", { name });
  };
  return { names, toggle };
}
