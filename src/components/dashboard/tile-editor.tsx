"use client";

import { Link2, MapPin, Plus, X } from "lucide-react";
import { motion, useReducedMotion } from "motion/react";
import Link from "next/link";
import { useState, type CSSProperties, type ReactNode } from "react";
import useSWR from "swr";
import { Button } from "@/components/arc/button/button";
import { ConfirmMorph } from "@/components/arc/confirm-morph/confirm-morph";
import { Checkbox } from "@/components/arc/checkbox/checkbox";
import { Dialog, DialogClose, DialogContent } from "@/components/arc/dialog/dialog";
import { Input } from "@/components/arc/input/input";
import { RadioCards } from "@/components/arc/radio-cards/radio-cards";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { Select } from "@/components/arc/select/select";
import { Switch } from "@/components/arc/switch/switch";
import { motionTokens } from "@/components/arc/lib/motion-tokens";
import { glassSheetClass } from "@/components/glass/glass";
import { usePhone } from "@/components/shell/use-phone";
import { KIND_INFO } from "@/lib/dashboard/catalog";
import { phoneTile, resizeTile } from "@/lib/dashboard/phone";
import { isWidget, SIZE_OPTIONS, spanOf, templateKey, templateOf, TILE_COLORS, TILE_ICONS, type DeviceState, type ScreenKind, type SizeOption, type TileColor, type TileConfig, type TileHold, type TileIcon, type TileKind, type TileOptions, type TileSize, type TileWhen, type TimerPreset } from "@/lib/dashboard/layout";
import type { SwitchableKind } from "@/lib/devices/types";
import type { Agenda } from "@/lib/widgets/calendar";
import { RoomPicker } from "./room-picker";
import { TILE_ICON_COMPONENTS, iconLabel } from "./tiles/tile-icons";
import styles from "./tile-editor.module.css";
import { uuid } from "@/lib/uuid";

export interface TileIdentity {
  /** The device id, or `camera:<id>`, that renames and room moves apply to. */
  id: string;
  name: string;
  sourceName?: string;
  room: string | null;
  sourceRoom?: string | null;
  /** RTSP cameras and Hearth scenes have no room. */
  roomEditable: boolean;
  /** The integration's name for the source, such as "Home Assistant". */
  source: string;
  /** For on/off devices: what Hearth shows it as, and what the integration calls it. */
  kind?: SwitchableKind;
  sourceKind?: SwitchableKind;
  /** Muted in Activity. */
  quiet?: boolean;
  /** For a doorbell: the camera a ring opens, null when Hearth finds one itself, and the cameras to choose from. */
  doorbellCamera?: { value: string | null; options: { value: string; name: string }[] };
  /** For a doorbell: whether its call shows Listen (the speaker) and Talk (the microphone). */
  doorbellButtons?: { listen: boolean; talk: boolean };
  /** For a sensor or button: whether Hearth treats it as the doorbell, ringing when it turns on. */
  asDoorbell?: boolean;
}

export type IdentityChange = { name?: string | null; room?: string | null; kind?: SwitchableKind | null; camera?: string | null; quiet?: boolean; hideListen?: boolean; hideTalk?: boolean; asDoorbell?: boolean };

export interface EditableTile {
  config: TileConfig;
  kind: TileKind;
  name: string;
  /** What the tile shows: the device, camera, or scene, or the weather place. Null when nothing is linked. */
  linkedName: string | null;
  identity?: TileIdentity;
  adjustable: boolean;
  icon: TileIcon | null;
  color: TileColor | null;
  /** How this tile can be tuned: what holding it may do, and whether it has an icon, colour, and status line. */
  tuning?: { holds: { value: string; label: string }[]; styled: boolean };
  /** For a camera: the devices its advanced view can show under the picture, and the ones suggested first. */
  cameraControls?: { choices: { value: string; name: string }[]; suggested: string[] };
  /** For a lock, garage door, or door: the cameras its camera button can show, and the pages it can open instead. */
  cameraLink?: { cameras: { value: string; name: string }[]; pages: { value: string; name: string }[] };
}

interface TileEditorProps {
  tile: EditableTile | null;
  onOpenChange: (open: boolean) => void;
  onChange: (patch: Partial<Omit<TileConfig, "id">>) => void;
  /** Renders the real tile for a config, without side effects such as opening a camera stream. */
  renderPreview: (config: TileConfig) => ReactNode;
  onRemove: () => void;
  rooms: string[];
  onIdentity: (change: IdentityChange) => void;
  /** Opens the chooser for what the tile shows: a device, or a place for weather. */
  onRelink: () => void;
  /** Extra actions for this kind of tile, such as editing a scene. */
  extra?: ReactNode;
  /** The devices a "Show when" can follow, with the states each can be in. */
  whenDevices: { value: string; name: string; states: DeviceState[] }[];
}

interface Preview {
  template?: SizeOption;
  icon?: TileIcon;
  color?: TileColor;
}

/** What a size gives this kind of tile: a light's tall tile is a slider, a lock's is one big button. */
function sizeNote(kind: TileKind, size: TileSize) {
  if (size === "1x1") return kind === "lock" ? "Tap to lock or unlock" : kind === "cover" ? "Tap to open or close" : kind === "scene" ? "Tap to run" : kind === "sensor" || kind === "binary_sensor" || kind === "event" ? "Just the reading" : SIZE_NOTES["1x1"];
  if (size === "1x2" && kind !== "light" && kind !== "fan") return kind === "lock" || kind === "cover" ? "One big button" : "A tall card";
  if (size === "2x2" && (kind === "lock" || kind === "cover")) return "State, name, and a button";
  return kind === "camera" ? CAMERA_SIZE_NOTES[size] : kind === "thermostat" ? THERMOSTAT_SIZE_NOTES[size] : SIZE_NOTES[size];
}

const SIZE_NOTES: Partial<Record<TileSize, string>> = {
  "1x1": "Tap to switch",
  "2x1": "Name and status",
  "1x2": "Vertical slider",
  "2x2": "Details and slider",
  "2x3": "A longer list",
  "2x4": "Full height",
  "3x3": "Room for every control",
  "4x2": "Panoramic",
  "4x3": "Big picture",
  "4x4": "The biggest square",
};

const CAMERA_SIZE_NOTES: Partial<Record<TileSize, string>> = {
  "2x2": "A glance",
  "3x3": "A closer look",
  "4x2": "Panoramic",
  "4x3": "Big picture",
  "4x4": "The biggest square",
};

const THERMOSTAT_SIZE_NOTES: Partial<Record<TileSize, string>> = {
  "2x2": "Minus and plus under the reading",
  "3x3": "A dial over the modes",
  "4x2": "Arrows, modes along the bottom",
  "4x3": "A dial beside the modes",
};

const NO_CAMERA = "__none";

const MANAGE_LABELS: Partial<Record<TileKind, string>> = {
  departures: "Choose stops",
  appliances: "Edit appliances", bins: "Edit bins", medications: "Edit medications", countdown: "Edit countdown", notes: "Manage notes", wifi: "Edit network", timers: "New timer", plants: "Edit plants",
};

const capitalize = (value: string) => value[0].toUpperCase() + value.slice(1);

export function TileEditor({ tile, onOpenChange, onChange, onRemove, onRelink, rooms, onIdentity, renderPreview, extra, whenDevices }: TileEditorProps) {
  const [preview, setPreview] = useState<Preview>({});
  const phone = usePhone();
  const config = tile && (phone ? phoneTile(tile.config) : tile.config);
  const styled = tile && tile.icon !== null;
  const options = tile ? SIZE_OPTIONS[tile.kind] : [];
  // Sliders need a level; a cover without one gets the tall and large cards instead.
  const blocked = (size: TileSize) => !tile?.adjustable && (tile?.kind === "light" || tile?.kind === "fan") && (size === "1x2" || size === "2x2");
  const shown: TileConfig | null = tile && config && {
    ...config,
    size: preview.template?.size ?? config.size,
    icon: preview.icon ?? tile.icon ?? undefined,
    color: preview.color ?? tile.color ?? undefined,
    options: preview.template ? { ...config.options, variant: preview.template.variant } : config.options,
  };
  const previewing = Boolean(preview.template || preview.icon || preview.color);
  const current = config ? templateOf(options, config) : undefined;
  const choose = (option: SizeOption) => tile && onChange(resizeTile(tile.config, option, phone));
  const close = (open: boolean) => {
    if (!open) setPreview({});
    onOpenChange(open);
  };

  return (
    <Dialog open={Boolean(tile)} onOpenChange={close}>
      <DialogContent className={`${glassSheetClass} ${styles.dialog}`} title={tile ? `Customize ${tile.name}` : "Customize"} description="Point at an option to preview it, choose it to keep it.">
        {tile && shown && (
          <div className={styles.body}>
            <TilePreview config={shown} label={previewing ? "Previewing" : "Current"}>{renderPreview(shown)}</TilePreview>
            <div className={styles.options}>
            <LinkSection tile={tile} onChange={onChange} onRelink={onRelink} rooms={rooms} onIdentity={onIdentity} />
            <section aria-labelledby="tile-size" className={styles.section}>
              <h3 id="tile-size" className={styles.heading}>Template</h3>
              <div
                onPointerOver={event => {
                  if (event.pointerType !== "mouse") return;
                  const card = (event.target as HTMLElement).closest<HTMLElement>("[data-card]");
                  const template = card ? options[Number(card.dataset.card)] : undefined;
                  if (template && !blocked(template.size)) setPreview(shown => ({ ...shown, template }));
                }}
                onPointerLeave={() => setPreview(shown => ({ ...shown, template: undefined }))}
              >
                <RadioCards
                  aria-labelledby="tile-size"
                  minColumnWidth={150}
                  value={current ? templateKey(current) : shown.size}
                  onValueChange={key => { const option = options.find(other => templateKey(other) === key); if (option) choose(option); }}
                  options={options.map(option => ({
                    value: templateKey(option),
                    label: option.label,
                    meta: option.size.replace("x", "×"),
                    description: option.note ?? sizeNote(tile.kind, option.size),
                    disabled: blocked(option.size),
                    disabledReason: blocked(option.size) ? "Needs a dimmable light or a fan with speeds" : undefined,
                  }))}
                />
              </div>
            </section>
            {styled && (
              <>
                <section aria-labelledby="tile-icon" className={styles.section}>
                  <h3 id="tile-icon" className={styles.heading}>Icon</h3>
                  <div role="radiogroup" aria-labelledby="tile-icon" className={styles.icons}>
                    {TILE_ICONS.map(icon => {
                      const Icon = TILE_ICON_COMPONENTS[icon];
                      return (
                        <button key={icon} type="button" role="radio" aria-checked={tile.icon === icon} aria-label={iconLabel(icon)} title={iconLabel(icon)} className={styles.iconOption}
                          onClick={() => onChange({ icon })} onPointerEnter={event => event.pointerType === "mouse" && setPreview(current => ({ ...current, icon }))} onPointerLeave={() => setPreview(current => ({ ...current, icon: undefined }))}>
                          <Icon size={20} strokeWidth={1.75} aria-hidden="true" />
                        </button>
                      );
                    })}
                  </div>
                </section>
                <section aria-labelledby="tile-color" className={styles.section}>
                  <h3 id="tile-color" className={styles.heading}>Colour</h3>
                  <div role="radiogroup" aria-labelledby="tile-color" className={styles.colors}>
                    {TILE_COLORS.map(color => (
                      <button key={color} type="button" role="radio" aria-checked={tile.color === color} aria-label={capitalize(color)} title={capitalize(color)} className={styles.colorOption} data-color={color}
                        onClick={() => onChange({ color })} onPointerEnter={event => event.pointerType === "mouse" && setPreview(current => ({ ...current, color }))} onPointerLeave={() => setPreview(current => ({ ...current, color: undefined }))} />
                    ))}
                  </div>
                </section>
              </>
            )}
            {tile.kind === "energy" && (
              <section aria-labelledby="tile-energy" className={styles.section}>
                <h3 id="tile-energy" className={styles.heading}>Cost</h3>
                <Input label="Price per kWh" type="number" min={0} max={10} step={0.01} defaultValue={tile.config.options?.price ?? ""} placeholder="0.13"
                  description="From your electricity bill, for today's cost. Leave it empty to hide the cost."
                  onBlur={event => { const price = Number(event.target.value); onChange({ options: { ...tile.config.options, price: price > 0 ? price : undefined } }); }} />
              </section>
            )}
            {tile.kind === "camera" && (
              <section aria-labelledby="tile-video" className={styles.section}>
                <h3 id="tile-video" className={styles.heading}>Video</h3>
                <SegmentedControl label="Video" value={tile.config.options?.video ?? "live"}
                  onValueChange={value => onChange({ options: { ...tile.config.options, video: value === "snapshots" ? "snapshots" : undefined } })}
                  options={[{ value: "live", label: "Live" }, { value: "snapshots", label: "Snapshots" }]} />
                <p className={styles.note}>{tile.config.options?.video === "snapshots"
                  ? "A fresh picture every so often, for a screen that stays on. Tap it to watch live for two minutes."
                  : "Streams the whole time it is on screen."}</p>
                {tile.config.options?.video === "snapshots" && (
                  <SegmentedControl label="New picture every" value={String(tile.config.options?.every ?? 30)}
                    onValueChange={value => onChange({ options: { ...tile.config.options, every: Number(value) } })}
                    options={[{ value: "10", label: "10 s" }, { value: "30", label: "30 s" }, { value: "60", label: "1 min" }, { value: "300", label: "5 min" }]} />
                )}
                {tile.cameraControls && <AdvancedCamera options={tile.config.options ?? {}} controls={tile.cameraControls} onChange={options => onChange({ options })} />}
              </section>
            )}
            {tile.kind === "timers" && <PresetsSection presets={tile.config.options?.presets ?? []} onChange={presets => onChange({ options: { ...tile.config.options, presets: presets.length ? presets : undefined } })} />}
            {tile.tuning && <TuningSection tile={tile} tuning={tile.tuning} onChange={onChange} />}
            {tile.identity?.kind && <AdvancedSection key={tile.identity.id} tile={tile} identity={{ ...tile.identity, kind: tile.identity.kind }} onChange={onChange} onIdentity={onIdentity} />}
            <WhenSection key={tile.config.id} when={tile.config.when} devices={whenDevices} onChange={when => onChange({ when })} />
            <div className={styles.actions}>
              <div className={styles.extra}>
                <ConfirmMorph label="Remove tile" prompt="Remove this tile?" confirmLabel="Remove" pendingLabel="Removing" doneLabel="Removed" onConfirm={() => { onRemove(); close(false); }} />
                {extra}
              </div>
              <DialogClose asChild><Button>Done</Button></DialogClose>
            </div>
            </div>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}

/** One-tap timers the household uses all the time, such as eggs or rice. Saved as they are typed, once each has a name and a length. */
function PresetsSection({ presets, onChange }: { presets: TimerPreset[]; onChange: (presets: TimerPreset[]) => void }) {
  const [rows, setRows] = useState(() => presets.map(preset => ({ ...preset, key: uuid() })));
  const update = (next: typeof rows) => {
    setRows(next);
    onChange(next.filter(row => row.label.trim() && row.minutes > 0).map(({ label, minutes }) => ({ label: label.trim(), minutes })));
  };
  return (
    <section aria-labelledby="tile-presets" className={styles.section}>
      <h3 id="tile-presets" className={styles.heading}>Presets</h3>
      <p className={styles.hint}>One tap starts these, before the plain lengths.</p>
      {rows.map((row, index) => (
        <div key={row.key} className={styles.presetRow}>
          <Input label="Name" value={row.label} maxLength={30} placeholder="Eggs" onChange={event => update(rows.map((item, position) => position === index ? { ...item, label: event.target.value } : item))} />
          <Input label="Minutes" type="number" min={0.25} max={1440} step={0.25} value={row.minutes || ""} onChange={event => update(rows.map((item, position) => position === index ? { ...item, minutes: Number(event.target.value) } : item))} />
          <Button type="button" variant="ghost" size="sm" aria-label={`Remove ${row.label || "preset"}`} onClick={() => update(rows.filter((_, position) => position !== index))}><X size={16} strokeWidth={1.75} aria-hidden="true" /></Button>
        </div>
      ))}
      {rows.length < 8 && <Button type="button" variant="secondary" size="sm" className={styles.presetAdd} onClick={() => setRows([...rows, { label: "", minutes: 0, key: uuid() }])}><Plus size={16} strokeWidth={1.75} aria-hidden="true" /> Add a preset</Button>}
    </section>
  );
}

function LinkSection({ tile, onChange, onRelink, rooms, onIdentity }: Pick<TileEditorProps, "onChange" | "onRelink" | "rooms" | "onIdentity"> & { tile: EditableTile }) {
  const { config } = tile;
  if (tile.kind === "weather") {
    return (
      <section aria-labelledby="tile-link" className={styles.section}>
        <h3 id="tile-link" className={styles.heading}>Place</h3>
        <div className={styles.link}>
          <MapPin size={16} strokeWidth={1.75} aria-hidden="true" />
          <span className={styles.linkName}>{tile.linkedName ?? "No place yet"}</span>
          <Button variant="secondary" size="sm" onClick={onRelink}>{tile.linkedName ? "Change" : "Choose"}</Button>
        </div>
        <SegmentedControl label="Units" value={config.options?.units ?? "C"} onValueChange={units => onChange({ options: { ...config.options, units: units as "C" | "F" } })} options={[{ value: "C", label: "Celsius" }, { value: "F", label: "Fahrenheit" }]} />
      </section>
    );
  }
  if (tile.kind === "calendar") return <CalendarChoice config={config} onChange={onChange} />;
  if (MANAGE_LABELS[tile.kind]) {
    return (
      <section aria-labelledby="tile-link" className={styles.section}>
        <h3 id="tile-link" className={styles.heading}>Shows</h3>
        <div className={styles.link}>
          <span className={styles.linkName}>{KIND_INFO[tile.kind].description}</span>
          <Button variant="secondary" size="sm" onClick={onRelink}>{MANAGE_LABELS[tile.kind]}</Button>
        </div>
      </section>
    );
  }
  if (isWidget(tile.kind)) return null;
  return (
    <section aria-labelledby="tile-link" className={styles.section}>
      <h3 id="tile-link" className={styles.heading}>Shows</h3>
      <div className={styles.link}>
        <Link2 size={16} strokeWidth={1.75} aria-hidden="true" />
        <span className={styles.linkName}>{tile.linkedName ?? "Not linked yet"}</span>
        <Button variant="secondary" size="sm" onClick={onRelink}>{tile.linkedName ? "Change" : "Link"}</Button>
      </div>
      {!tile.linkedName && (
        <Input label="Name" placeholder={KIND_INFO[tile.kind].label} defaultValue={config.label ?? ""} maxLength={60}
          onBlur={event => onChange({ label: event.target.value.trim() || undefined })} />
      )}
      {tile.identity && <IdentityFields key={tile.identity.id} identity={tile.identity} rooms={rooms} onIdentity={onIdentity} />}
    </section>
  );
}

/** Advanced mode: a tap opens the camera large, with the chosen devices' controls under it. */
function AdvancedCamera({ options, controls, onChange }: { options: TileOptions; controls: NonNullable<EditableTile["cameraControls"]>; onChange: (options: TileOptions) => void }) {
  const chosen = options.controls ?? [];
  const names = new Map(controls.choices.map(choice => [choice.value, choice.name]));
  const left = controls.choices.filter(choice => !chosen.includes(choice.value));
  const set = (next: string[]) => onChange({ ...options, controls: next.length ? next : undefined });
  return (
    <>
      <Switch label="Advanced mode" checked={Boolean(options.advanced)}
        onCheckedChange={on => onChange({ ...options, advanced: on || undefined, controls: on ? (options.controls ?? (controls.suggested.length ? controls.suggested : undefined)) : options.controls })} />
      <p className={styles.note}>{options.advanced ? "Tap the camera to open it large, with these controls underneath." : "Tap the camera to open it large, with the lock, garage door, or lights near it underneath."}</p>
      {options.advanced && (
        <>
          {chosen.length > 0 && (
            <ul className={styles.controlChips} aria-label="Controls under the camera">
              {chosen.map(id => (
                <li key={id} className={styles.controlChip}>
                  <span>{names.get(id) ?? "A device that is gone"}</span>
                  <button type="button" onClick={() => set(chosen.filter(item => item !== id))} aria-label={`Take ${names.get(id) ?? "it"} off`}><X size={14} strokeWidth={1.75} aria-hidden="true" /></button>
                </li>
              ))}
            </ul>
          )}
          {left.length > 0 && chosen.length < 8 && (
            <Select label="Add a control" placeholder="Choose a device" value="" onValueChange={id => id && set([...chosen, id])}
              options={left.map(choice => ({ value: choice.value, label: choice.name }))} />
          )}
        </>
      )}
    </>
  );
}

/** Settings that belong to this one tile: its own name, what it shows, how it lights up, and what holding it does. */
function TuningSection({ tile, tuning, onChange }: { tile: EditableTile; tuning: NonNullable<EditableTile["tuning"]>; onChange: TileEditorProps["onChange"] }) {
  const { config } = tile;
  const options = config.options ?? {};
  const set = (patch: Partial<TileOptions>) => onChange({ options: { ...options, ...patch } });
  const holdDefault = tuning.holds.some(hold => hold.value === "controls") ? "controls" : "none";
  return (
    <section aria-labelledby="tile-tuning" className={styles.section}>
      <h3 id="tile-tuning" className={styles.heading}>On this tile</h3>
      <Input label="Name on this tile" placeholder={tile.linkedName ?? undefined} defaultValue={config.label ?? ""} maxLength={60}
        description="Only this tile. Leave it empty to use the device's name."
        onBlur={event => onChange({ label: event.target.value.trim() || undefined })} />
      <div className={styles.switches}>
        <Switch label="Show the room" checked={!options.hideRoom} onCheckedChange={on => set({ hideRoom: on ? undefined : true })} />
        {tuning.styled && <Switch label="Show the status" checked={!options.hideStatus} onCheckedChange={on => set({ hideStatus: on ? undefined : true })} />}
        {tuning.styled && config.size !== "1x2" && <Switch label="Glow in its colour when on" checked={Boolean(options.glow)} onCheckedChange={on => set({ glow: on || undefined })} />}
      </div>
      <Select label="When held" value={options.hold ?? holdDefault} onValueChange={value => set({ hold: value === holdDefault ? undefined : value as TileHold })}
        options={[...tuning.holds, { value: "none", label: "Nothing" }]} />
      {tile.cameraLink && tile.cameraLink.cameras.length > 0 && (
        <>
          <Select label="Camera button" value={options.camera ?? NO_CAMERA} description="A small camera button on this tile, to see what is there before you open it."
            onValueChange={value => set(value === NO_CAMERA ? { camera: undefined, cameraOpens: undefined } : { camera: value })}
            options={[{ value: NO_CAMERA, label: "None" }, ...tile.cameraLink.cameras.map(camera => ({ value: camera.value, label: camera.name }))]} />
          {options.camera && (
            <Select label="The camera button opens" value={options.cameraOpens ?? "view"} onValueChange={value => set({ cameraOpens: value === "view" ? undefined : value as `page:${string}` })}
              options={[{ value: "view", label: "The camera, full screen" }, ...tile.cameraLink.pages.map(page => ({ value: `page:${page.value}`, label: `The ${page.name} page` }))]} />
          )}
        </>
      )}
    </section>
  );
}

const ALWAYS = "always";
const STATE_WORDS: Record<DeviceState, string> = { on: "On", off: "Off", open: "Open", closed: "Closed", locked: "Locked", unlocked: "Unlocked", above: "Above", below: "Below" };
const SCREEN_CHOICES: { value: ScreenKind | typeof ALWAYS; label: string }[] = [
  { value: ALWAYS, label: "Every screen" }, { value: "phone", label: "Phones" }, { value: "tablet", label: "Tablets and computers" }, { value: "wall", label: "Wall tablets" },
];

/** Shows the tile only while a device is in a state, only on one kind of screen, or both. */
function WhenSection({ when, devices, onChange }: { when: TileWhen | undefined; devices: TileEditorProps["whenDevices"]; onChange: (when: TileWhen | undefined) => void }) {
  const rule = when?.device;
  const chosen = rule && devices.find(device => device.value === rule.id);
  const set = (next: TileWhen) => onChange(next.device || next.screen ? next : undefined);
  const pick = (id: string) => {
    const device = devices.find(item => item.value === id);
    set({ ...when, device: device ? { id, is: device.states[0], ...(device.states[0] === "above" ? { value: 20 } : {}) } : undefined });
  };
  return (
    <section aria-labelledby="tile-when" className={styles.section}>
      <h3 id="tile-when" className={styles.heading}>Show when</h3>
      <Select label="Device" value={rule?.id ?? ALWAYS} onValueChange={pick}
        options={[{ value: ALWAYS, label: "Any time" }, ...(rule && !chosen ? [{ value: rule.id, label: "A device that is gone" }] : []), ...devices.map(device => ({ value: device.value, label: device.name }))]} />
      {rule && chosen && (
        <SegmentedControl label="Is" value={rule.is} options={chosen.states.map(state => ({ value: state, label: STATE_WORDS[state] }))}
          onValueChange={is => set({ ...when, device: { id: rule.id, is: is as DeviceState, ...(is === "above" || is === "below" ? { value: rule.value ?? 20 } : {}) } })} />
      )}
      {rule && (rule.is === "above" || rule.is === "below") && (
        <Input key={`${rule.id}:${rule.is}`} label="Value" type="number" step="any" defaultValue={rule.value ?? ""}
          onBlur={event => { const value = Number(event.target.value); if (event.target.value.trim() && Number.isFinite(value)) set({ ...when, device: { ...rule, value } }); }} />
      )}
      <Select label="Screen" value={when?.screen ?? ALWAYS} onValueChange={screen => set({ ...when, screen: screen === ALWAYS ? undefined : screen as ScreenKind })}
        options={SCREEN_CHOICES} />
      <p className={styles.note}>{when ? "Hidden while this does not hold, and the tiles around it close up. You still see it while editing." : "Always on the dashboard."}</p>
    </section>
  );
}

/** Hearth's own name and room for the linked device; the integration keeps its own. */
function IdentityFields({ identity, rooms, onIdentity }: { identity: TileIdentity; rooms: string[]; onIdentity: TileEditorProps["onIdentity"] }) {
  const [name, setName] = useState(identity.name);
  const commit = () => {
    const next = name.trim();
    if (!next) return setName(identity.name);
    if (next !== identity.name) onIdentity({ name: next === identity.sourceName ? null : next });
  };
  return (
    <div className={styles.identity}>
      <div className={styles.nameField}>
        <Input label="Name" value={name} maxLength={60} onChange={event => setName(event.target.value)} onBlur={commit}
          onKeyDown={event => { if (event.key === "Enter") { event.preventDefault(); commit(); } }}
          description={identity.sourceName ? undefined : `Changes it in Hearth only. ${identity.source} keeps its own name.`} />
        {identity.sourceName && (
          <p className={styles.note}>
            {identity.source} calls it {identity.sourceName}.
            <button type="button" className={styles.restore} onClick={() => { setName(identity.sourceName ?? identity.name); onIdentity({ name: null }); }}>Use that</button>
          </p>
        )}
      </div>
      {identity.roomEditable && (
        <RoomPicker rooms={rooms} value={identity.room} sourceRoom={identity.sourceRoom} sourceLabel={identity.source} onChange={room => onIdentity({ room })} />
      )}
      {identity.quiet !== undefined && (
        <Switch label="Show in Activity" checked={!identity.quiet} onCheckedChange={shown => onIdentity({ quiet: !shown })} />
      )}
      {identity.asDoorbell !== undefined && (
        <Switch label="This is a doorbell" checked={identity.asDoorbell} onCheckedChange={on => onIdentity({ asDoorbell: on })} />
      )}
      {identity.doorbellCamera && (
        <Select label="Camera at the door" value={identity.doorbellCamera.value ?? NO_DOOR_CAMERA}
          description={identity.doorbellCamera.options.length ? "A ring fills the screen with this camera, with Listen and Talk." : "Connect the doorbell's camera to see who is there when it rings."}
          onValueChange={value => onIdentity({ camera: value === NO_DOOR_CAMERA ? null : value })}
          options={[{ value: NO_DOOR_CAMERA, label: "None" }, ...identity.doorbellCamera.options.map(option => ({ value: option.value, label: option.name }))]} />
      )}
      {identity.doorbellButtons && (
        <>
          <Switch label="Show Listen (speaker)" checked={identity.doorbellButtons.listen} onCheckedChange={on => onIdentity({ hideListen: !on })} />
          <Switch label="Show Talk (microphone)" checked={identity.doorbellButtons.talk} onCheckedChange={on => onIdentity({ hideTalk: !on })} />
        </>
      )}
    </div>
  );
}

const NO_DOOR_CAMERA = "none";

type ShownAs = SwitchableKind | "outlet";
const SHOWN_AS: { value: ShownAs; label: string }[] = [{ value: "light", label: "Light" }, { value: "switch", label: "Switch" }, { value: "fan", label: "Fan" }, { value: "outlet", label: "Outlet" }];
const KIND_WORDS: Record<SwitchableKind, string> = { light: "light", switch: "switch", fan: "fan" };
/** The icon each choice brings; light and fan take their kind's own default. An outlet is a switch with the plug icon. */
const SHOWN_AS_ICONS: Record<ShownAs, TileIcon | undefined> = { light: undefined, fan: undefined, switch: "power", outlet: "plug" };
const AUTO_ICONS = new Set(Object.values(SHOWN_AS_ICONS));

/** What an on/off device shows as in Hearth, for every tile of it; the choice also sets this tile's icon unless one was picked. */
function AdvancedSection({ tile, identity, onChange, onIdentity }: { tile: EditableTile; identity: TileIdentity & { kind: SwitchableKind }; onChange: TileEditorProps["onChange"]; onIdentity: TileEditorProps["onIdentity"] }) {
  const value: ShownAs = identity.kind === "switch" && tile.config.icon === "plug" ? "outlet" : identity.kind;
  const sourceKind = identity.sourceKind;
  const choose = (next: ShownAs) => {
    const kind = next === "outlet" ? "switch" : next;
    if (kind !== identity.kind) onIdentity({ kind: kind === (identity.sourceKind ?? identity.kind) ? null : kind });
    if (AUTO_ICONS.has(tile.config.icon)) onChange({ icon: SHOWN_AS_ICONS[next] });
  };
  return (
    <section aria-labelledby="tile-advanced" className={styles.section}>
      <h3 id="tile-advanced" className={styles.heading}>Advanced</h3>
      <div className={styles.nameField}>
        <span className={styles.fieldLabel} aria-hidden="true">Show as</span>
        <SegmentedControl label="Show as" className={styles.kindChoice} value={value} options={SHOWN_AS} onValueChange={next => choose(next as ShownAs)} />
        <p className={styles.note}>
          {sourceKind
            ? <>{identity.source} calls it a {KIND_WORDS[sourceKind]}. <button type="button" className={styles.restore} onClick={() => choose(sourceKind)}>Use that</button></>
            : `For a light switch ${identity.source} files as a fan, or the reverse.`}
        </p>
      </div>
    </section>
  );
}

function CalendarChoice({ config, onChange }: { config: TileConfig; onChange: TileEditorProps["onChange"] }) {
  const { data } = useSWR<Agenda>("/api/calendar", (url: string) => fetch(url).then(response => response.json()));
  const chosen = config.options?.calendars;
  const calendars = data?.calendars ?? [];
  const toggle = (id: string, on: boolean) => {
    const current = chosen ?? calendars.map(calendar => calendar.id);
    const next = on ? [...new Set([...current, id])] : current.filter(item => item !== id);
    onChange({ options: { ...config.options, calendars: next.length === calendars.length ? undefined : next } });
  };
  return (
    <section aria-labelledby="tile-calendars" className={styles.section}>
      <h3 id="tile-calendars" className={styles.heading}>Calendars</h3>
      {calendars.length === 0 ? (
        <p className={styles.note}>No calendars yet. <Link href="/settings#calendars">Add one in Settings</Link>.</p>
      ) : (
        <div className={styles.calendars}>
          {calendars.map(calendar => (
            <Checkbox key={calendar.id} label={calendar.name} checked={!chosen || chosen.includes(calendar.id)} onCheckedChange={on => toggle(calendar.id, on === true)} />
          ))}
        </div>
      )}
    </section>
  );
}

const CELL = 128;
const GAP = 16;
const STAGE_HEIGHT = 260;
const STAGE_WIDTH = 252;

/** The real tile at true grid proportions, scaled to fit the stage so text and controls look exactly as they will. */
function TilePreview({ config, label, children }: { config: TileConfig; label: string; children: ReactNode }) {
  const reduce = useReducedMotion();
  const { columns, rows } = spanOf(config.size);
  const width = columns * CELL + (columns - 1) * GAP;
  const height = rows * CELL + (rows - 1) * GAP;
  const scale = Math.min(1, STAGE_WIDTH / width, STAGE_HEIGHT / height);
  return (
    <figure className={styles.stage} style={{ "--stage-height": `${STAGE_HEIGHT + 56}px` } as CSSProperties} aria-label={`${label} tile, ${config.size.replace("x", " by ")}`}>
      <motion.div className={styles.frame} animate={{ width: width * scale, height: height * scale }} initial={false} transition={reduce ? { duration: 0 } : motionTokens.spring.smooth}>
        <div className={styles.scaled} style={{ width, height, transform: `scale(${scale})` }} inert>{children}</div>
      </motion.div>
      <figcaption className={styles.stageLabel}>{label} · {config.size.replace("x", "×")}</figcaption>
    </figure>
  );
}
