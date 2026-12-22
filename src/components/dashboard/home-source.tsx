"use client";

import { createContext, useCallback, useContext, useEffect, useMemo, useState, useSyncExternalStore, type ReactNode } from "react";
import { SWRConfig, type Middleware } from "swr";
import type { ActionResult, CreatedResult } from "@/lib/action-helpers";
import { addPage, addRoom, deletePage, deleteScene, dismissTile, movePage, removeRoom, renamePage, renameRoom, reorderRooms, saveLayout, updateDevice } from "@/lib/actions";
import { DemoHome } from "@/lib/demo/demo-home";
import { demoResponse } from "@/lib/demo/demo-responses";
import type { TileConfig } from "@/lib/dashboard/layout";
import type { HearthScene } from "@/lib/scenes/types";
import type { Device, DeviceCommand } from "@/lib/devices/types";
import type { HomeSnapshot, SceneRun } from "@/lib/home";
import { DEMO_CAMERA_PICTURES } from "@/lib/integrations/demo-simulation";
import type { ItemData, ItemKind, WidgetItem } from "@/lib/widgets/items";
import { commandCue, cue } from "@/lib/sound";

/** How often the demo's simulation moves on: the thermostat drifts, the garage door finishes, the music plays on. */
const TICK_MS = 5000;
const OK_RESULT: ActionResult = { ok: true };

const DemoContext = createContext<DemoHome | null>(null);

/** The signed-out demo home when inside `/demo`, otherwise null for the real one. */
export const useDemoHome = () => useContext(DemoContext);

/** The still a demo camera shows, from the samples Hearth ships with. */
export const demoCameraStill = (deviceId: string) => `/samples/${DEMO_CAMERA_PICTURES[deviceId.split(":").pop() ?? ""] ?? "front-door-doorbell.jpg"}`;

/** Answers every SWR read in the demo from the browser, so it never reaches a route that needs a session. */
const answeredBy = (home: DemoHome): Middleware => useSWRNext => (key, fetcher, config) => {
  const answer = async (url: string) => {
    const data = demoResponse(url, home);
    if (data === undefined) throw new Error("This is not part of the demo home.");
    return data;
  };
  return useSWRNext(typeof key === "string" ? key : null, answer as typeof fetcher, config);
};

/** Runs everything inside it on an in-memory demo home, with its own SWR cache. */
export function DemoHomeProvider({ children }: { children: ReactNode }) {
  const [home] = useState(() => new DemoHome());
  const swr = useMemo(() => ({ provider: () => new Map(), use: [answeredBy(home)] }), [home]);
  useEffect(() => {
    const timer = setInterval(() => home.tick(), TICK_MS);
    return () => clearInterval(timer);
  }, [home]);
  return <DemoContext value={home}><SWRConfig value={swr}>{children}</SWRConfig></DemoContext>;
}

const REAL_ACTIONS = { saveLayout, updateDevice, deleteScene, dismissTile, addPage, renamePage, deletePage, movePage, addRoom, renameRoom, removeRoom, reorderRooms };
type HomeActions = typeof REAL_ACTIONS;

const NAMELESS = { ok: false as const, error: "Give it a name." };
/** A trimmed name, or nothing when there is none to keep. */
const named = (name: unknown) => typeof name === "string" && name.trim() ? name.trim() : null;

/** The actions the dashboard saves through: the server's, or ones that change the demo home in memory. */
export function useHomeActions(): HomeActions {
  const demo = useDemoHome();
  return useMemo(() => demo ? {
    saveLayout: async (tiles: unknown, pageId?: string) => { demo.saveLayout(tiles as TileConfig[], pageId); return OK_RESULT; },
    updateDevice: async (deviceId: string, change: unknown) => { demo.rename(deviceId, change as { name?: string | null; room?: string | null }); return OK_RESULT; },
    deleteScene: async () => OK_RESULT,
    dismissTile: async () => OK_RESULT,
    addPage: async (name: unknown): Promise<CreatedResult> => { const value = named(name); return value ? { ok: true, id: demo.addPage(value) } : NAMELESS; },
    renamePage: async (id: string, name: unknown) => { const value = named(name); if (!value) return NAMELESS; demo.renamePage(id, value); return OK_RESULT; },
    deletePage: async (id: string) => { demo.deletePage(id); return OK_RESULT; },
    movePage: async (id: string, by: number) => { demo.movePage(id, by); return OK_RESULT; },
    addRoom: async (name: unknown) => { const value = named(name); if (!value) return NAMELESS; demo.addRoom(value); return OK_RESULT; },
    renameRoom: async (from: string, to: unknown) => { const value = named(to); if (!value) return NAMELESS; demo.renameRoom(from, value); return OK_RESULT; },
    removeRoom: async (name: string) => { demo.removeRoom(name); return OK_RESULT; },
    reorderRooms: async (order: unknown) => { demo.reorderRooms(order as string[]); return OK_RESULT; },
  } : REAL_ACTIONS, [demo]);
}

const subscribeNone = () => () => {};

/** `useHome` for the demo: the same shape, with every command and edit applied to the in-memory home at once. */
export function useDemoHomeState(demo: DemoHome | null) {
  const home = useSyncExternalStore(demo?.subscribe ?? subscribeNone, () => demo?.read(), () => undefined);
  const refresh = useCallback(async (): Promise<HomeSnapshot | undefined> => demo?.read(), [demo]);
  const send = useCallback(async (device: Device, command: DeviceCommand) => {
    try {
      demo?.send(device, command);
      const sound = commandCue(device, command);
      if (sound) cue(...sound);
    } catch (error) {
      cue("error", { emphasis: "subtle" });
      throw error;
    }
  }, [demo]);
  const runScene = useCallback(async (scene: HearthScene): Promise<SceneRun> => {
    for (const action of scene.actions) {
      const device = demo?.read().devices.find(item => item.id === action.deviceId);
      if (device) demo?.send(device, action.command);
    }
    cue("success");
    return { ran: scene.actions.length, failed: [] };
  }, [demo]);
  const saveItem = useCallback(async (kind: ItemKind, data: unknown, id?: string) => ({ ok: true as const, id: demo?.saveItem(kind, data, id) ?? "" }), [demo]);
  const removeItem = useCallback(async (id: string): Promise<ActionResult> => { demo?.removeItem(id); return OK_RESULT; }, [demo]);
  const changeItem = useCallback(async <K extends ItemKind>(item: WidgetItem<K>, change: (data: ItemData<K>) => ItemData<K>): Promise<ActionResult> => {
    demo?.changeItem(item.id, data => change(data as ItemData<K>) as WidgetItem["data"]);
    return OK_RESULT;
  }, [demo]);
  return { home, error: undefined, isLoading: home === undefined, live: true, refresh, send, runScene, saveItem, removeItem, changeItem };
}
