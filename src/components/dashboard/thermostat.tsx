"use client";

import { animate, motion, useMotionValue, useReducedMotion } from "motion/react";
import { ChevronDown, ChevronUp, ChartLine, Droplets, Fan, Flame, Minus, Plus, Power, SlidersHorizontal, Snowflake, SunSnow, type LucideIcon } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/arc/popover/popover";
import { SlotText } from "@/components/arc/slot-text/slot-text";
import { TextShimmer } from "@/components/arc/text-shimmer/text-shimmer";
import { motionTokens } from "@/components/arc/lib/motion-tokens";
import { glassClass, glassSheetClass } from "@/components/glass/glass";
import { OptionChips } from "./option-chips";
import { FanTimer } from "./fan-timer";
import { ThermostatDial, type DialTone } from "./thermostat-dial";
import { useNow } from "./use-now";
import { usePending } from "./use-pending";
import { fanDuration, fanMinutesLeft } from "@/lib/devices/fan-timer";
import { clamp, type DeviceCommand, type ThermostatDevice, type ThermostatMode } from "@/lib/devices/types";
import type { TileSize } from "@/lib/dashboard/layout";
import { cue } from "@/lib/sound";
import styles from "./thermostat.module.css";

const COMMIT_DELAY_MS = 700;
const SETTLE_MS = 10_000;
const RESTING_GLOW = 0.42;
const MODES: Record<ThermostatMode, { label: string; icon: LucideIcon }> = {
  off: { label: "Off", icon: Power }, heat: { label: "Heat", icon: Flame }, cool: { label: "Cool", icon: Snowflake },
  auto: { label: "Auto", icon: SunSnow }, dry: { label: "Dry", icon: Droplets }, fan: { label: "Fan", icon: Fan },
};
const ORDER: ThermostatMode[] = ["heat", "cool", "auto", "dry", "fan"];

/**
 * Compact is the reading over the name with minus and plus along the bottom; wide sets arrows right of the reading with
 * the modes below; large is the dial over the modes, and wide large the dial with the modes stacked beside it.
 */
type Layout = "compact" | "wide" | "large" | "wide-large";
const layoutOf = (size?: TileSize): Layout => size === "4x2" ? "wide" : size === "3x3" ? "large" : size === "4x3" ? "wide-large" : "compact";

export const formatTemperature = (value: number) => Number.isInteger(value) ? String(value) : value.toFixed(1);

interface ThermostatProps {
  onOpenHistory?: () => void;
  device: ThermostatDevice;
  size?: TileSize;
  /** A scaled-down copy, as in the tile editor. The rolling digits measure through the scale and overlap, so it shows plain text. */
  preview?: boolean;
  onCommand: (command: DeviceCommand) => Promise<void>;
}

export function Thermostat({ device, size, preview = false, onCommand, onOpenHistory }: ThermostatProps) {
  const reduce = useReducedMotion();
  const layout = layoutOf(size);
  const now = useNow(10_000);
  const root = useRef<HTMLElement>(null);
  /** The reading's digits measure their width once, so a resized tile gets fresh ones instead of digits that overlap. */
  const [fit, setFit] = useState(0);
  const lastOn = useRef<ThermostatMode>(device.mode !== "off" ? device.mode : device.modes.find(mode => mode !== "off") ?? "heat");
  const [draft, setDraft] = useState<number | null>(null);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [slow, track] = usePending();
  const timer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);

  const warmRest = useMotionValue(0);
  const coolRest = useMotionValue(0);
  const warmPulse = useMotionValue(0);
  const coolPulse = useMotionValue(0);

  const target = draft ?? device.target;
  const off = device.mode === "off" || !device.available;
  const demand = device.current === null || target === null ? 0 : target - device.current;
  const heating = !off && (device.action === "heating" || (device.action === null && (device.mode === "heat" || device.mode === "auto") && demand > 0.3));
  const cooling = !off && (device.action === "cooling" || (device.action === null && (device.mode === "cool" || device.mode === "auto") && demand < -0.3));

  useEffect(() => {
    const settle = reduce ? { duration: 0 } : motionTokens.spring.smooth;
    animate(warmRest, heating ? RESTING_GLOW : 0, settle);
    animate(coolRest, cooling ? RESTING_GLOW : 0, settle);
  }, [heating, cooling, reduce, warmRest, coolRest]);

  const settle = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  useEffect(() => () => { clearTimeout(timer.current); clearTimeout(settle.current); }, []);

  // A sent target stays on screen until the thermostat reports it, or for a while if it never does, so the number
  // doesn't flick back to the old one between the command and Home Assistant's update.
  if (draft !== null && !pending && device.target === draft) setDraft(null);

  useEffect(() => { if (device.mode !== "off") lastOn.current = device.mode; }, [device.mode]);

  useEffect(() => {
    const element = root.current;
    if (!element) return;
    const observer = new ResizeObserver(([entry]) => setFit(Math.round(entry.contentRect.width / 16) * 1000 + Math.round(entry.contentRect.height / 16)));
    observer.observe(element);
    return () => observer.disconnect();
  }, []);

  function pulse(direction: 1 | -1) {
    if (reduce) return;
    const [glow, other] = direction > 0 ? [warmPulse, coolPulse] : [coolPulse, warmPulse];
    animate(other, 0, { duration: motionTokens.duration.fast });
    animate(glow, [glow.get(), 1, 0.6, 0], { duration: 1.9, times: [0, 0.1, 0.45, 1], ease: "easeOut" });
  }

  async function commit(value: number) {
    setPending(true);
    setError(null);
    try {
      await onCommand({ type: "targetTemperature", value });
      clearTimeout(settle.current);
      settle.current = setTimeout(() => setDraft(null), SETTLE_MS);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "The thermostat did not accept the change.");
      setDraft(null);
    } finally {
      setPending(false);
    }
  }

  function nudge(direction: 1 | -1) {
    if (target === null) return;
    change(clamp(Math.round((target + direction * device.step) / device.step) * device.step, device.min, device.max), true);
  }

  /** A new target from the arrows, the keys, or the dial; `settled` once it is let go, which sends it after a pause. */
  function change(next: number, settled: boolean) {
    if (off || target === null) return;
    clearTimeout(timer.current);
    clearTimeout(settle.current);
    if (next !== target) {
      cue("select", { emphasis: "subtle", direction: next > target ? "forward" : "back" });
      setDraft(next);
    }
    if (!settled) return;
    if (device.target === next) return setDraft(null);
    if (device.target !== null) pulse(next > device.target ? 1 : -1);
    timer.current = setTimeout(() => commit(next), COMMIT_DELAY_MS);
  }

  const fanLeft = device.fanMode === "on" ? fanMinutesLeft(device.fanUntil, now) : null;
  const fanNote = fanLeft !== null ? `Fan · ${fanDuration(fanLeft)} left` : device.fanTimer && device.fanMode === "on" ? "Fan on" : null;
  const tone: DialTone = off ? "off" : heating ? "warm" : cooling ? "cool" : device.mode === "heat" ? "warm" : device.mode === "cool" ? "cool" : "neutral";
  // On, the set temperature is the large number with the room's under it; off, the room's own reading is.
  const showsTarget = !off && target !== null;
  const shown = showsTarget ? target : device.current;
  const indoor = showsTarget && device.current !== null ? `Indoor ${formatTemperature(device.current)}°${device.humidity === null ? "" : ` · ${Math.round(device.humidity)}%`}`
    : device.humidity === null ? null : `${Math.round(device.humidity)}% humidity`;
  const action = !device.available ? "Unavailable" : device.mode === "off" ? "Off"
    : heating ? "Heating" : cooling ? "Cooling" : device.mode === "dry" ? "Drying" : device.mode === "fan" ? "Fan only" : "Holding";
  const status = device.available ? [action, indoor].filter(Boolean).join(" · ") : action;
  const dial = (layout === "large" || layout === "wide-large") && target !== null;
  const sideModes = dial && layout === "wide-large";
  const press = reduce ? undefined : { scale: 0.92 };
  const fail = (cause: unknown) => setError(cause instanceof Error ? cause.message : "Could not change that.");
  /** Sends a change that shows at once; it settles when the thermostat answers, having shown any failure. */
  const send = (command: DeviceCommand) => {
    setError(null);
    return onCommand(command).catch(fail);
  };
  const setMode = (mode: ThermostatMode) => void track("mode", mode, send({ type: "thermostatMode", mode }));
  const modes = ORDER.filter(mode => device.modes.includes(mode));
  const options = !preview && (device.presets.length > 0 || device.fanModes.length > 0) && (
    <Popover>
      <PopoverTrigger asChild>
        <button type="button" className={styles.history} aria-label={`${device.name} comfort and fan`} title="Comfort and fan">
          <SlidersHorizontal size={15} strokeWidth={1.75} aria-hidden="true" />
        </button>
      </PopoverTrigger>
      <PopoverContent align="end" className={`${glassSheetClass} ${styles.options}`}>
        {device.presets.length > 0 && <OptionChips label="Comfort" value={device.preset} options={device.presets} disabled={!device.available} busy={slow.preset}
          onChoose={preset => void track("preset", preset, send({ type: "thermostatPreset", preset }))} />}
        {device.fanTimer ? <FanTimer device={{ ...device, fanTimer: device.fanTimer }} tone={tone} onCommand={send} />
          : device.fanModes.length > 0 && <OptionChips label="Fan" value={device.fanMode} options={device.fanModes} disabled={!device.available} busy={slow.fan}
            onChoose={mode => void track("fan", mode, send({ type: "thermostatFan", mode }))} />}
        {error && <p className={styles.optionsError} role="alert">{error}</p>}
      </PopoverContent>
    </Popover>
  );
  const canPower = device.modes.includes("off") && modes.length > 0;

  const canRaise = !off && target !== null && target < device.max;
  const canLower = !off && target !== null && target > device.min;
  const adjust = (direction: 1 | -1) => (
    <motion.button type="button" className={styles.adjust} onClick={() => nudge(direction)} whileTap={press} disabled={direction > 0 ? !canRaise : !canLower}
      aria-label={direction > 0 ? "Raise temperature" : "Lower temperature"}>
      {direction > 0 ? <Plus size={18} strokeWidth={2} aria-hidden="true" /> : <Minus size={18} strokeWidth={2} aria-hidden="true" />}
    </motion.button>
  );
  const compactState = pending && target !== null ? `Setting to ${formatTemperature(target)}°`
    : showsTarget && device.current !== null ? `${action} · Indoor ${formatTemperature(device.current)}°` : action;
  const up = (
    <motion.button type="button" className={styles.step} onClick={() => nudge(1)} whileTap={press} disabled={!canRaise} aria-label={target === null ? "Raise temperature" : `Raise to ${formatTemperature(Math.min(device.max, target + device.step))}°`}>
      <ChevronUp size={30} strokeWidth={1.75} aria-hidden="true" />
    </motion.button>
  );
  const down = (
    <motion.button type="button" className={styles.step} onClick={() => nudge(-1)} whileTap={press} disabled={!canLower} aria-label={target === null ? "Lower temperature" : `Lower to ${formatTemperature(Math.max(device.min, target - device.step))}°`}>
      <ChevronDown size={30} strokeWidth={1.75} aria-hidden="true" />
    </motion.button>
  );
  const reading = (
    <p className={styles.reading}>
      {preview ? <span className={styles.number}>{shown === null ? "--" : formatTemperature(shown)}</span>
        : <SlotText key={fit} value={shown === null ? "--" : formatTemperature(shown)} spins={0} duration={0.45} stagger={0.04} announce={!dial} className={styles.number} />}
      <span className={styles.degree} aria-hidden="true">°</span>
    </p>
  );
  const statusLine = (
    <p className={styles.status} aria-live="polite">
      {error ? <span className={styles.error}>{error}</span> : <TextShimmer active={pending}>{pending && target !== null ? `Setting to ${formatTemperature(target)}°` : status}</TextShimmer>}
    </p>
  );
  const fanLine = fanNote && <span className={styles.fanNote}><Fan size={13} strokeWidth={1.75} aria-hidden="true" />{fanNote}</span>;
  const errorLine = error && <p className={styles.status} aria-live="polite"><span className={styles.error}>{error}</span></p>;
  const power = canPower && (
    <motion.button type="button" className={styles.power} whileTap={press} aria-pressed={!off} onClick={() => setMode(off ? lastOn.current : "off")} aria-label={off ? `Turn ${device.name} on` : `Turn ${device.name} off`} title={off ? "Turn on" : "Turn off"}>
      <Power size={15} strokeWidth={1.75} aria-hidden="true" />
    </motion.button>
  );
  const modeButtons = modes.length > 1 && (
    <div role="radiogroup" aria-label="Mode" className={styles.modes}>
      {modes.map(mode => {
        const { label, icon: Icon } = MODES[mode];
        const busy = device.mode === mode && slow.mode === mode;
        return (
          <motion.button key={mode} type="button" role="radio" aria-checked={device.mode === mode} aria-busy={busy || undefined} className={styles.mode} data-mode={mode} whileTap={press} onClick={() => device.mode !== mode && setMode(mode)} aria-label={label} title={label}>
            {busy ? <span className={styles.spinner} aria-hidden="true" /> : <Icon size={18} strokeWidth={1.75} aria-hidden="true" />}
            <span>{label}</span>
          </motion.button>
        );
      })}
    </div>
  );

  const glow = (
    <>
      <motion.span className={styles.warm} style={{ opacity: warmRest }} aria-hidden="true" />
      <motion.span className={styles.cool} style={{ opacity: coolRest }} aria-hidden="true" />
      <motion.span className={`${styles.warm} ${styles.flash}`} style={{ opacity: warmPulse }} aria-hidden="true" />
      <motion.span className={`${styles.cool} ${styles.flash}`} style={{ opacity: coolPulse }} aria-hidden="true" />
    </>
  );
  const rootProps = { ref: root, className: `${glassClass()} ${styles.root}`, "aria-labelledby": `${device.id}-name`, "data-off": off || undefined, "data-layout": layout };

  if (layout === "compact") return (
    <section {...rootProps}>
      {glow}
      <div className={styles.compactTop}>{reading}{power}</div>
      <div className={styles.compactText}>
        <h2 id={`${device.id}-name`} className={styles.name}>{device.name}</h2>
        <p className={styles.status} aria-live="polite">
          {error ? <span className={styles.error}>{error}</span> : <TextShimmer active={pending}>{compactState}</TextShimmer>}
        </p>
      </div>
      <div className={styles.adjustRow}>{adjust(-1)}{adjust(1)}</div>
    </section>
  );

  return (
    <section {...rootProps} data-dial={dial || undefined}>
      {glow}
      <header className={styles.header}>
        <h2 id={`${device.id}-name`} className={styles.name}>{device.name}</h2>
        <span className={styles.headerEnd}>
          {onOpenHistory && (
            <button type="button" className={styles.history} onClick={onOpenHistory} aria-label={`${device.name} temperature history`} title="History">
              <ChartLine size={15} strokeWidth={1.75} aria-hidden="true" />
            </button>
          )}
          {options}
          <span className={styles.unit}>°{device.unit}</span>
          {power}
        </span>
      </header>

      {dial ? (
        <div className={styles.dialPanel}>
          <div className={styles.dialArea}>
            <ThermostatDial name={device.name} unit={device.unit} value={target} current={device.current} min={device.min} max={device.max} step={device.step}
              tone={tone} active={heating || cooling} disabled={off || preview} format={formatTemperature} onChange={change}>
              <span className={styles.dialAction}><TextShimmer active={pending}>{pending ? "Setting" : action}</TextShimmer></span>
              {reading}
              {indoor && <span className={styles.dialIndoor}>{indoor}</span>}
              {fanLine}
            </ThermostatDial>
          </div>
          {sideModes && modeButtons}
          {errorLine}
        </div>
      ) : layout === "large" ? (
        <div className={styles.stack}>{up}{reading}{statusLine}{fanLine}{down}</div>
      ) : (
        <div className={styles.panel}>
          <div className={styles.readout}>{reading}{statusLine}{fanLine}</div>
          <div className={styles.steps}>{up}{down}</div>
        </div>
      )}

      {!sideModes && modeButtons}
    </section>
  );
}
