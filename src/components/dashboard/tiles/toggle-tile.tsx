"use client";

import type { CSSProperties } from "react";
import { glassClass } from "@/components/glass/glass";
import type { TileConfig } from "@/lib/dashboard/layout";
import { defaultStyle } from "@/lib/dashboard/style";
import type { DeviceCommand, FanDevice, LightDevice, SwitchDevice } from "@/lib/devices/types";
import { hasControls, lightTint } from "../light-controls";
import { LevelPill } from "./level-pill";
import { TILE_ICON_COMPONENTS } from "./tile-icons";
import styles from "./tile.module.css";
import level from "./level-tile.module.css";
import { LevelOverlay } from "./level-overlay";
import { DeskLamp } from "@/components/shell/desk-lamp";
import { HangingBulb } from "@/components/shell/hanging-bulb";
import { useLongPress } from "./use-long-press";
import { brightnessFill } from "./brightness-fill";
import { useDeviceError } from "./use-device-error";

export type ToggleDevice = LightDevice | SwitchDevice | FanDevice;

interface ToggleTileProps {
  device: ToggleDevice;
  config: TileConfig;
  onCommand: (command: DeviceCommand) => Promise<void>;
  /** False while the dashboard is being edited, so a tap selects instead of switching the device. */
  interactive?: boolean;
  /** Opens colour, white, and brightness controls; lights only. */
  onOpenControls?: () => void;
  /** Overrides the press and hold; null turns it off. */
  onHold?: (() => void) | null;
}

const levelOf = (device: ToggleDevice) => device.kind === "light" ? device.brightness : device.kind === "fan" ? device.speed : 0;
const hasLevel = (device: ToggleDevice) => (device.kind === "light" && device.dimmable) || (device.kind === "fan" && device.adjustable);

export function describeDevice(device: ToggleDevice, shownLevel = levelOf(device)) {
  if (!device.available) return "Not responding";
  if (!device.on || shownLevel === 0) return "Off";
  return hasLevel(device) ? `${shownLevel}%` : "On";
}

/** Only the fan icon turns, so a running fan shown as a lamp or a vent does not spin. */
const SPINNING_ICONS = new Set<string>(["fan"]);

/** Lights, switches, and fans: tap to switch, with a vertical level in the tall and large templates. */
export function ToggleTile({ device, config, onCommand, interactive = true, onOpenControls, onHold }: ToggleTileProps) {
  const { error, attempt } = useDeviceError(device);
  const style = defaultStyle(device);
  const Icon = TILE_ICON_COMPONENTS[config.icon ?? style.icon];
  const color = config.color ?? style.color;
  // Home Assistant is asked to reach an unavailable device before each command, so a dozing one can still be switched.
  const disabled = !interactive;
  const spin = device.kind === "fan" && device.on && SPINNING_ICONS.has(config.icon ?? style.icon) ? { "--spin-duration": `${Math.max(0.5, 3 - device.speed / 100 * 2.4)}s` } as CSSProperties : undefined;
  const controls = device.kind === "light" && hasControls(device) && interactive && device.available ? onOpenControls : undefined;
  const press = useLongPress(onHold === undefined ? controls : onHold ?? undefined);
  const swatchTint = device.kind === "light" ? lightTint(device) : null;
  // A white light glows warm yellow; only a coloured one takes its colour onto the tile.
  const tint = device.kind === "light" && device.colorMode === "color" ? swatchTint : null;
  const colorable = device.kind === "light" && (device.supportsColor || device.temperatureRange !== null);

  const run = (command: DeviceCommand) => attempt(() => onCommand(command));
  const toggle = () => run({ type: "power", on: !device.on });
  const commitLevel = (value: number) => run(device.kind === "fan" ? { type: "fanSpeed", value } : value === 0 ? { type: "power", on: false } : { type: "brightness", value });

  const shown = config.icon ?? style.icon;
  const bulb = device.kind === "light" && shown === "lightbulb";
  const lamp = device.kind === "light" && (shown === "lamp" || shown === "lamp-desk");
  const icon = (size: number) => (
    <span className={styles.icon} data-spin={spin ? "" : undefined} style={spin} aria-hidden="true">
      {bulb ? <HangingBulb on={device.on && device.available} size={Math.round(size * 1.3)} tint={tint} />
        : lamp ? <DeskLamp on={device.on && device.available} size={Math.round(size * 1.25)} tint={tint} />
        : <Icon size={size} strokeWidth={1.75} />}
    </span>
  );
  const shared = { "data-kind": device.kind, "data-color": color, "data-unavailable": !device.available || undefined, "data-size": config.size, "data-tinted": tint ? "" : undefined, "data-glow": config.options?.glow || undefined, style: tint ? { "--tile-color": tint } as CSSProperties : undefined };
  const detail = [device.room, config.options?.hideStatus ? null : describeDevice(device)].filter(Boolean).join(" · ");
  const swatch = controls && colorable && (
    <button type="button" className={`${styles.swatch} ${glassClass("pill")}`} onClick={controls} aria-label={`Colour and brightness for ${device.name}`} title="Colour and brightness">
      <span className={styles.swatchDot} style={swatchTint ? { "--swatch": swatchTint } as CSSProperties : undefined} aria-hidden="true" />
    </button>
  );

  if ((config.size === "1x2" || config.size === "2x2") && hasLevel(device)) {
    const label = `${device.name} ${device.kind === "fan" ? "speed" : "brightness"}`;
    if (config.size === "1x2") {
      return (
        <div className={`${glassClass("panel")} ${styles.tile} ${level.tall}`} {...shared} {...press} data-template="slider">
          <LevelPill label={label} value={levelOf(device)} on={device.on} disabled={disabled} onToggle={toggle} onCommit={commitLevel} className={level.fullPill}>
            {shown => (
              <LevelOverlay shown={shown}>
                <span className={level.reading}>{shown === 0 ? "Off" : `${shown}%`}</span>
                <span className={level.foot}>
                  {icon(22)}
                  <span className={styles.name}>{device.name}</span>
                  {error ? <span className={`${styles.meta} ${styles.error}`}>{error}</span> : !device.available && <span className={styles.meta}>{describeDevice(device)}</span>}
                </span>
              </LevelOverlay>
            )}
          </LevelPill>
          {swatch}
        </div>
      );
    }
    return (
      <div className={`${glassClass("panel")} ${styles.tile} ${level.large}`} {...shared} {...press} data-template="large" data-on={device.on || undefined}>
        <button type="button" className={level.largeBody} onClick={toggle} disabled={disabled} data-haptic aria-pressed={device.on} aria-label={`${device.name}, ${describeDevice(device)}`}>
          <span className={styles.badge}>{icon(24)}</span>
          <span className={styles.text}>
            <span className={styles.name}>{device.name}</span>
            {(error || detail) && <span className={`${styles.meta} ${error ? styles.error : ""}`}>{error ?? detail}</span>}
          </span>
        </button>
        <LevelPill label={label} value={levelOf(device)} on={device.on} disabled={disabled} onToggle={toggle} onCommit={commitLevel} className={level.sidePill} />
        {swatch}
      </div>
    );
  }

  const fill = brightnessFill(device, config.size);
  const filled = fill === null ? {} : {
    "data-fill": fill >= 40 ? "high" : "low",
    style: { ...shared.style, "--fill": `${fill}%` } as CSSProperties,
  };
  const tile = (
    <button
      type="button"
      className={`${glassClass("panel")} ${styles.tile} ${styles.press}`}
      {...shared}
      {...filled}
      {...press}
      data-template="toggle"
      data-on={device.on || undefined}
      data-haptic
      onClick={toggle}
      disabled={disabled}
      aria-pressed={device.on}
      aria-label={`${device.name}${device.room ? ` in ${device.room}` : ""}, ${describeDevice(device)}`}
      title={error ?? undefined}
    >
      {config.size === "1x1" ? (
        <>
          {fill !== null && <span className={styles.fill} aria-hidden="true" />}
          {icon(28)}
          <span className={styles.name}>{device.name}</span>
        </>
      ) : (
        <>
          <span className={styles.badge}>{icon(22)}</span>
          <span className={styles.text}>
            <span className={styles.name}>{device.name}</span>
            {(error || detail) && <span className={`${styles.meta} ${error ? styles.error : ""}`}>{error ?? detail}</span>}
          </span>
        </>
      )}
    </button>
  );
  if (!swatch || config.size === "1x1") return tile;
  return <div className={styles.frame}>{tile}{swatch}</div>;
}
