"use client";

import { useState } from "react";
import { FAN_STOPS, fanDuration, fanMinutesLeft, fanStopIndex, fanStopLabel, fanStopMark } from "@/lib/devices/fan-timer";
import { fanRest, type DeviceCommand, type ThermostatDevice } from "@/lib/devices/types";
import { useNow } from "./use-now";
import { usePending } from "./use-pending";
import { OptionChips } from "./option-chips";
import { StopSlider } from "./stop-slider";
import type { DialTone } from "./thermostat-dial";
import styles from "./fan-timer.module.css";

const clock = new Intl.DateTimeFormat(undefined, { hour: "numeric", minute: "2-digit" });
const MARKS = FAN_STOPS.map((_, index) => index);

interface FanTimerProps {
  device: ThermostatDevice & { fanTimer: "native" | "scripted" };
  /** The thermostat's colour now, which the slider fills with. */
  tone: DialTone;
  /** Sends a command; it settles once the thermostat has answered, and has already shown any failure. */
  onCommand: (command: DeviceCommand) => Promise<void>;
}

/** A thermostat fan as one slider, from off through timed runs to on until it is turned off, with any speeds it has as chips. */
export function FanTimer({ device, tone, onCommand }: FanTimerProps) {
  const now = useNow(10_000);
  const [slow, track] = usePending();
  const [draft, setDraft] = useState<number | null>(null);
  const rest = fanRest(device.fanModes) ?? "auto";
  const speeds = device.fanModes.filter(mode => mode !== rest && mode !== "on");
  const left = device.fanMode === "on" ? fanMinutesLeft(device.fanUntil, now) : null;
  const shown = fanStopIndex(device.fanMode, left);
  const at = draft ?? shown;
  const commit = (index: number) => {
    setDraft(null);
    if (index !== shown) void onCommand({ type: "thermostatFanTimer", minutes: FAN_STOPS[index] });
  };
  const minutes = FAN_STOPS[at];
  const value = draft === null && left !== null ? fanDuration(left) : fanStopLabel(at);
  const detail = minutes === 0 ? rest === "auto" ? "Runs with heating and cooling" : " "
    : minutes === null ? device.fanTimer === "native" ? "Nest stops it after 12 hours" : "No timer"
    : `Off at ${clock.format(draft === null && device.fanUntil ? Date.parse(device.fanUntil) : now + minutes * 60_000)}`;

  return (
    <div className={styles.fan} data-tone={tone}>
      <div className={styles.run}>
        <span className={styles.label}>Fan</span>
        <div className={styles.value} aria-live="polite">
          <output>{value}</output>
          <span>{detail}</span>
        </div>
        <StopSlider label="Fan" count={FAN_STOPS.length} index={at} disabled={!device.available}
          valueText={fanStopLabel} marks={MARKS} markText={fanStopMark} onInput={setDraft} onCommit={commit} />
      </div>
      {speeds.length > 0 && (
        <OptionChips label="Fan speed" value={device.fanMode} options={speeds} disabled={!device.available} busy={slow.fan}
          onChoose={mode => void track("fan", mode, onCommand({ type: "thermostatFan", mode }))} />
      )}
      {left !== null && device.fanTimer === "scripted" && (
        <p className={styles.note}>Home Assistant turns the fan back when time is up. If Home Assistant restarts before then, the fan stays on.</p>
      )}
    </div>
  );
}
