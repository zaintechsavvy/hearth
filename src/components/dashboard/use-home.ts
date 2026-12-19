"use client";

import { useCallback, useEffect, useSyncExternalStore } from "react";
import useSWR, { mutate as mutateKey } from "swr";
import type { ActionResult } from "@/lib/action-helpers";
import { deleteWidgetItem, saveWidgetItem } from "@/lib/widget-actions";
import type { ItemData, ItemKind, WidgetItem } from "@/lib/widgets/items";
import { applyCommand, type Device, type DeviceCommand } from "@/lib/devices/types";
import { LIGHT, LIGHT_POLL_MS } from "@/lib/light-mode";
import { markSent } from "@/lib/sent-here";
import type { HomeSnapshot, SceneRun } from "@/lib/home";
import { applyScene, type HearthScene } from "@/lib/scenes/types";
import { commandCue, cue } from "@/lib/sound";
import { useDemoHome, useDemoHomeState } from "./home-source";
import { uuid } from "@/lib/uuid";

const KEY = "/api/home";
const STREAM = "/api/home/stream";
/** Only while the live stream is down; while it is up, it delivers every change. */
const FALLBACK_POLL_MS = 15_000;
/** The server sends a ping every 15 seconds, so a stream silent for longer has died, as one does when a tablet sleeps. */
const STREAM_STALE_MS = 20_000;
/** A wake fires `visibilitychange`, `pageshow`, and `focus` together; they load the home once. */
const WAKE_ONCE_MS = 1000;
/** In light mode, when the home is loaded again after a command, so its effect shows without the stream. */
const FOLLOW_UP_MS = [1000, 3000];

/** How long a connection that stops answering keeps its last devices on screen before Hearth says so. */
const STEADY_MS = 120_000;
const failingSince = new Map<string, number>();
let lastGood: HomeSnapshot | null = null;

/** An update with no name, or one made up from an id, keeps the real name already shown. */
export function keepNames(devices: Device[], previous: Device[] = []): Device[] {
  if (!devices.some(device => !device.name || device.nameGuessed)) return devices;
  const named = new Map(previous.filter(device => device.name && !device.nameGuessed).map(device => [device.id, device.name]));
  return devices.map(device => {
    const name = named.get(device.id);
    return name && (!device.name || device.nameGuessed) ? { ...device, name, nameGuessed: false } : device;
  });
}

/**
 * Rides out a connection missing one look, as a hosted Hearth's can when it reaches home slowly: its last devices
 * stay on the dashboard and the warning waits, unless the connection is still not answering two minutes on.
 */
function steady(next: HomeSnapshot): HomeSnapshot {
  const previous = lastGood;
  let devices = keepNames(next.devices, previous?.devices);
  let integrations = next.integrations;
  for (const integration of next.integrations) {
    if (integration.ok) {
      failingSince.delete(integration.id);
      continue;
    }
    const since = failingSince.get(integration.id) ?? Date.now();
    failingSince.set(integration.id, since);
    const kept = previous?.devices.filter(device => device.integrationId === integration.id) ?? [];
    if (Date.now() - since > STEADY_MS || kept.length === 0) continue;
    devices = [...devices, ...kept];
    integrations = integrations.map(item => item.id === integration.id ? { ...item, ok: true, error: null, deviceCount: kept.length } : item);
  }
  const result = devices === next.devices ? next : { ...next, devices, integrations };
  lastGood = result;
  return result;
}

async function fetchHome(url: string): Promise<HomeSnapshot> {
  const response = await fetch(url, { cache: "no-store" });
  if (!response.ok) throw new Error("Could not load your home.");
  return steady(await response.json());
}

/** Each light's last brightness while on, since an integration reports a light that is off at 0. */
const levels = new Map<string, number>();
function rememberLevels(devices: Device[]) {
  for (const device of devices) if (device.kind === "light" && device.on && device.brightness > 0) levels.set(device.id, device.brightness);
}

/** What a command will look like once done: a light switched on comes back at its last brightness rather than 0. */
function predict(device: Device, command: DeviceCommand): Device {
  const next = applyCommand(device, command);
  return next.kind === "light" && next.dimmable && next.on && next.brightness === 0 ? { ...next, brightness: levels.get(device.id) ?? 100 } : next;
}

/** How long a command just sent outranks a pushed snapshot that still shows the device as it was. */
const SETTLE_MS = 8000;
/**
 * How long a command still outranks snapshots once one has agreed with it. Many integrations report the commanded
 * state at once, then a poll of the device itself that still has the old one, then the new one; this rides out that
 * stale report instead of letting the slider spring back.
 */
const AGREED_MS = 2500;
/** Commands sent from this screen, kept until snapshots have agreed with them for a while, or they age out. */
const recent = new Map<string, { command: DeviceCommand; at: number; agreedAt?: number }>();

/** Whether a snapshot shows a command done; a light reports a brightness a point off what it was sent. */
function agrees(device: Device, command: DeviceCommand) {
  if (command.type === "brightness" && device.kind === "light") return device.on && Math.abs(device.brightness - command.value) <= 1;
  // A timer's end is reckoned on the server a moment after the prediction's, so only whether one runs must match.
  if (command.type === "thermostatFanTimer" && device.kind === "thermostat") {
    const predicted = applyCommand(device, command);
    return device.fanMode === predicted.fanMode && !device.fanUntil === !predicted.fanUntil;
  }
  return same(applyCommand(device, command), device);
}

/** Whether a sent command still outranks `device` as a snapshot reports it, noting when a snapshot first agrees. */
export function outranks(device: Device, sent: { command: DeviceCommand; at: number; agreedAt?: number }, now: number) {
  if (now - sent.at > SETTLE_MS) return false;
  if (agrees(device, sent.command)) {
    sent.agreedAt ??= now;
    return false;
  }
  return sent.agreedAt === undefined || now - sent.agreedAt < AGREED_MS;
}
const finished = (sent: { at: number; agreedAt?: number }, now: number) => now - sent.at > SETTLE_MS || (sent.agreedAt !== undefined && now - sent.agreedAt >= AGREED_MS);
const same = (a: Device, b: Device) => JSON.stringify(a) === JSON.stringify(b);
/** Tells every reader of the home that the pending commands changed, so each shows them at once. */
const pending = { version: 0, listeners: new Set<() => void>() };
const changedPending = () => { pending.version++; for (const listener of pending.listeners) listener(); };

/**
 * The home with every command still on its way laid over it. Each one is laid over whatever the home is now, so two
 * quick taps both show at once and neither undoes the other while the first is still being answered.
 */
function withPending(snapshot: HomeSnapshot): HomeSnapshot {
  if (!recent.size) return snapshot;
  const now = Date.now();
  let changed = false;
  const devices = snapshot.devices.map(device => {
    const sent = recent.get(device.id);
    if (!sent || !outranks(device, sent, now)) return device;
    changed = true;
    return predict(device, sent.command);
  });
  return changed ? { ...snapshot, devices } : snapshot;
}

/**
 * A snapshot built before the server applied a command, which can arrive just after it returns, would flip the tile
 * back for a moment. While a command is fresh, such a snapshot keeps the commanded state; one that agrees retires it.
 */
function reconcile(snapshot: HomeSnapshot): HomeSnapshot {
  rememberLevels(snapshot.devices);
  if (!recent.size) return snapshot;
  const now = Date.now();
  let changed = false;
  const devices = snapshot.devices.map(device => {
    const sent = recent.get(device.id);
    if (!sent) return device;
    if (!outranks(device, sent, now)) {
      if (finished(sent, now)) recent.delete(device.id);
      return device;
    }
    changed = true;
    return predict(device, sent.command);
  });
  return changed ? { ...snapshot, devices } : snapshot;
}

/**
 * One live stream for the whole page, however many tiles read the home: each open stream rebuilds the home on the
 * server for every change, so a stream per tile made every change slow to arrive. Pushed snapshots wait while a
 * command is in flight, so a toggle never flickers back to its old state.
 */
const shared = { source: null as EventSource | null, heardAt: 0, wokeAt: 0, watchdog: undefined as ReturnType<typeof setInterval> | undefined, users: 0, live: false, inFlight: 0, held: null as HomeSnapshot | null, listeners: new Set<() => void>() };

const notifyLive = (live: boolean) => {
  shared.live = live;
  for (const listener of shared.listeners) listener();
};

/**
 * Waking the screen loads the home at once, alongside opening the stream again unless it is open and was heard from
 * lately: a tablet that slept can hold a stream that looks open but died, or one waiting out its retry, and either
 * would leave changes made since off the screen for seconds. The last home stays on screen until the new one lands.
 */
function wake() {
  if (document.visibilityState !== "visible" || shared.users === 0 || Date.now() - shared.wokeAt < WAKE_ONCE_MS) return;
  shared.wokeAt = Date.now();
  reopenIfStale();
  void mutateKey(KEY);
}

/** Loads the home again soon after a command in light mode, where no stream delivers the change. */
function followUp() {
  if (LIGHT) for (const ms of FOLLOW_UP_MS) setTimeout(() => void mutateKey(KEY), ms);
}

/** A hidden page closes the stream, so a sleeping screen holds no connection open on the server. */
function onVisibility() {
  if (document.visibilityState === "visible") return wake();
  shared.source?.close();
  shared.source = null;
}

function reopenIfStale() {
  if (LIGHT || document.visibilityState !== "visible" || shared.users === 0) return;
  if (shared.source && shared.source.readyState !== EventSource.CLOSED && Date.now() - shared.heardAt < STREAM_STALE_MS) return;
  shared.source?.close();
  shared.source = null;
  open();
}

function open() {
  if (!shared.source) {
    const source = new EventSource(STREAM);
    shared.heardAt = Date.now();
    source.addEventListener("snapshot", event => {
      shared.heardAt = Date.now();
      notifyLive(true);
      const snapshot = reconcile(steady(JSON.parse((event as MessageEvent<string>).data) as HomeSnapshot));
      if (shared.inFlight > 0) shared.held = snapshot;
      else void mutateKey(KEY, snapshot, { revalidate: false });
    });
    source.addEventListener("ping", () => { shared.heardAt = Date.now(); });
    source.addEventListener("activity", () => {
      shared.heardAt = Date.now();
      for (const listener of activityListeners) listener();
    });
    source.addEventListener("error", () => notifyLive(false));
    shared.source = source;
  }
}

const wakeEvents = () => [[window, "online"], [window, "focus"], [window, "pageshow"]] as const;

function connect() {
  shared.users++;
  if (shared.users === 1) {
    for (const [target, type] of wakeEvents()) target.addEventListener(type, wake);
    document.addEventListener("visibilitychange", onVisibility);
    if (!LIGHT) shared.watchdog = setInterval(reopenIfStale, STREAM_STALE_MS / 2);
  }
  if (!LIGHT && document.visibilityState === "visible") open();
  return () => {
    shared.users--;
    if (shared.users > 0) return;
    for (const [target, type] of wakeEvents()) target.removeEventListener(type, wake);
    document.removeEventListener("visibilitychange", onVisibility);
    clearInterval(shared.watchdog);
    shared.source?.close();
    shared.source = null;
    notifyLive(false);
  };
}

function settle() {
  shared.inFlight--;
  if (shared.inFlight === 0 && shared.held) {
    const snapshot = reconcile(shared.held);
    shared.held = null;
    void mutateKey(KEY, snapshot, { revalidate: false });
  }
}

const activityListeners = new Set<() => void>();

/** Calls `reload` whenever the server writes a line to Activity, which the snapshot that told of the change came too soon to show. */
export function useActivityWritten(reload: () => unknown) {
  useEffect(() => {
    const listener = () => void reload();
    activityListeners.add(listener);
    return () => void activityListeners.delete(listener);
  }, [reload]);
}

/** The home: the signed-in person's, or the in-memory demo home inside `/demo`. */
export function useHome() {
  const demo = useDemoHome();
  const real = useLiveHome(!demo);
  const shown = useDemoHomeState(demo);
  return demo ? shown : real;
}

/** The home, kept current by Server-Sent Events, with polling as a fallback or, in light mode, instead. Commands and widget edits apply at once and roll back if they fail. */
function useLiveHome(enabled: boolean) {
  const live = useSyncExternalStore(listener => { shared.listeners.add(listener); return () => shared.listeners.delete(listener); }, () => shared.live, () => false);
  const { data, error, isLoading, mutate } = useSWR<HomeSnapshot>(enabled ? KEY : null, fetchHome, { refreshInterval: LIGHT ? LIGHT_POLL_MS : live ? 0 : FALLBACK_POLL_MS, revalidateOnFocus: false, keepPreviousData: true });
  // Read so a change to the pending commands renders every reader again, which lays them over the home below.
  useSyncExternalStore(listener => { pending.listeners.add(listener); return () => pending.listeners.delete(listener); }, () => pending.version, () => 0);
  const home = data && withPending(data);

  useEffect(() => enabled ? connect() : undefined, [enabled]);

  /** Adds or edits a widget item, showing it straight away; the saved id replaces the stand-in once the server has it. */
  const saveItem = useCallback(async (kind: ItemKind, data: unknown, id?: string) => {
    const standIn = id ?? `pending-${uuid()}`;
    shared.inFlight++;
    try {
      await mutate(current => current && {
        ...current,
        widgets: id ? current.widgets.map(item => item.id === id ? { ...item, data: data as WidgetItem["data"] } : item)
          : [...current.widgets, { id: standIn, kind, data: data as WidgetItem["data"], position: Number.MAX_SAFE_INTEGER } as WidgetItem],
      }, { revalidate: false });
      const result = await saveWidgetItem(kind, data, id);
      if (result.ok) await mutate(current => current && { ...current, widgets: current.widgets.map(item => item.id === standIn ? { ...item, id: result.id } : item) }, { revalidate: false });
      else await mutate();
      return result;
    } finally {
      settle();
    }
  }, [mutate]);

  const removeItem = useCallback(async (id: string) => {
    shared.inFlight++;
    try {
      await mutate(current => current && { ...current, widgets: current.widgets.filter(item => item.id !== id) }, { revalidate: false });
      const result = await deleteWidgetItem(id);
      if (!result.ok) await mutate();
      return result;
    } finally {
      settle();
    }
  }, [mutate]);

  /** Runs a widget action, showing its effect on the item straight away and rolling back if the server refuses it. */
  const changeItem = useCallback(async <K extends ItemKind>(item: WidgetItem<K>, change: (data: ItemData<K>) => ItemData<K>, action: () => Promise<ActionResult>) => {
    shared.inFlight++;
    try {
      await mutate(current => current && { ...current, widgets: current.widgets.map(entry => entry.id === item.id ? { ...entry, data: change(entry.data as ItemData<K>) } : entry) }, { revalidate: false });
      const result = await action();
      if (!result.ok) await mutate();
      return result;
    } finally {
      settle();
    }
  }, [mutate]);

  const send = useCallback(async (device: Device, command: DeviceCommand, pin?: string) => {
    markSent(device.id);
    shared.inFlight++;
    rememberLevels([device]);
    // A change behind a PIN or an alarm code waits for the server to accept the code, so a wrong one never looks like it worked.
    const guarded = Boolean(pin || (command.type === "alarm" && command.code));
    const show = () => { recent.set(device.id, { command, at: Date.now() }); changedPending(); };
    const sound = commandCue(device, command);
    const sounded = () => { if (sound) cue(...sound); };
    if (!guarded) { show(); sounded(); }
    try {
      const response = await fetch(`/api/devices/${encodeURIComponent(device.id)}`, {
        method: "POST",
        headers: { "Content-Type": "application/json", ...(pin ? { "X-Hearth-Pin": pin } : {}) },
        body: JSON.stringify(command),
      });
      if (!response.ok) {
        if (recent.get(device.id)?.command === command) { recent.delete(device.id); changedPending(); }
        cue("error", { emphasis: "subtle" });
        throw new Error((await response.json().catch(() => null))?.error ?? "The device did not respond.");
      }
      if (guarded) { show(); sounded(); }
      followUp();
    } finally {
      settle();
    }
  }, []);

  const runScene = useCallback(async (scene: HearthScene): Promise<SceneRun> => {
    markSent(...scene.actions.map(action => action.deviceId));
    shared.inFlight++;
    try {
      let outcome: SceneRun = { ran: 0, failed: [] };
      await mutate(async current => {
        const response = await fetch(`/api/scenes/${scene.id}`, { method: "POST" });
        const body = await response.json().catch(() => null);
        if (!response.ok) { cue("error"); throw new Error(body?.error ?? "The scene did not run."); }
        outcome = body as SceneRun;
        cue(outcome.failed.length ? "warning" : "success");
        followUp();
        return current && { ...current, devices: applyScene(current.devices, scene.actions) };
      }, {
        optimisticData: current => current ? { ...current, devices: applyScene(current.devices, scene.actions) } : (current as unknown as HomeSnapshot),
        rollbackOnError: true,
        revalidate: false,
      });
      return outcome;
    } finally {
      settle();
    }
  }, [mutate]);

  return { home, error, isLoading, live, refresh: mutate, send, runScene, saveItem, removeItem, changeItem };
}
