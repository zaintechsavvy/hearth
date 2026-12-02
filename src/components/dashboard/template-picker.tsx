"use client";

import { useMemo, useState } from "react";
import { Button } from "@/components/arc/button/button";
import { Dialog, DialogContent } from "@/components/arc/dialog/dialog";
import { glassClass, glassSheetClass } from "@/components/glass/glass";
import { KIND_INFO } from "@/lib/dashboard/catalog";
import { spanOf, type TileConfig } from "@/lib/dashboard/layout";
import { arrange } from "@/lib/dashboard/placement";
import { fitsHome, TEMPLATES, templateTiles, type DashboardTemplate } from "@/lib/dashboard/templates";
import type { HomeSnapshot } from "@/lib/home";
import { TILE_ICON_COMPONENTS } from "./tiles/tile-icons";
import styles from "./template-picker.module.css";

export interface TemplateChoice {
  template: DashboardTemplate;
  tiles: TileConfig[];
  usable: boolean;
}

/** A template's tiles drawn small on the eight-column grid, each with its kind's icon. */
export function TemplatePreview({ tiles }: { tiles: TileConfig[] }) {
  const cells = arrange(tiles.map(tile => tile.id), id => spanOf(tiles.find(tile => tile.id === id)!.size), 8, id => tiles.find(tile => tile.id === id)?.at?.[8]);
  const rows = Math.max(4, ...tiles.map(tile => cells.get(tile.id)!.row + spanOf(tile.size).rows));
  return (
    <span className={styles.preview} style={{ aspectRatio: `8 / ${rows}`, gridTemplateRows: `repeat(${rows}, minmax(0, 1fr))` }} aria-hidden="true">
      {tiles.map(tile => {
        const { column, row } = cells.get(tile.id)!, { columns, rows: height } = spanOf(tile.size), info = KIND_INFO[tile.kind];
        const Icon = TILE_ICON_COMPONENTS[info.icon];
        return (
          <span key={tile.id} className={styles.block} data-color={info.color} style={{ gridColumn: `${column + 1} / span ${columns}`, gridRow: `${row + 1} / span ${height}` }}>
            <Icon size={columns * height > 1 ? 14 : 10} strokeWidth={2} />
          </span>
        );
      })}
    </span>
  );
}

export function useTemplateChoices(home: Pick<HomeSnapshot, "devices" | "cameras" | "scenes">) {
  const { devices, cameras, scenes } = home;
  return useMemo<TemplateChoice[]>(() => TEMPLATES.map(template => {
    const tiles = templateTiles(template, { devices, cameras, scenes });
    return { template, tiles, usable: fitsHome(tiles) };
  }), [devices, cameras, scenes]);
}

export function TemplateGrid({ choices, onChoose, disabled = false, className }: { choices: TemplateChoice[]; onChoose: (choice: TemplateChoice) => void; disabled?: boolean; className?: string }) {
  return (
    <div className={[styles.templates, className].filter(Boolean).join(" ")}>
      {choices.map(choice => (
        <button key={choice.template.id} type="button" className={styles.template} disabled={disabled || !choice.usable} onClick={() => onChoose(choice)}>
          <TemplatePreview tiles={choice.tiles} />
          <span className={styles.name}>{choice.template.name}</span>
          <span className={styles.note}>{choice.usable ? choice.template.description : "Nothing connected fits it yet"}</span>
        </button>
      ))}
    </div>
  );
}

interface TemplatePickerProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  home: Pick<HomeSnapshot, "devices" | "cameras" | "scenes">;
  /** How many tiles the page has now; any at all and applying asks first. */
  replacing: number;
  onApply: (template: DashboardTemplate, tiles: TileConfig[]) => void;
}

/** Pick a template, see it filled with this home's devices, and confirm before it replaces the tiles already there. */
export function TemplatePicker({ open, onOpenChange, home, replacing, onApply }: TemplatePickerProps) {
  const choices = useTemplateChoices(home);
  const [pending, setPending] = useState<TemplateChoice | null>(null);
  const close = (next: boolean) => {
    if (!next) setPending(null);
    onOpenChange(next);
  };
  const apply = (choice: TemplateChoice) => {
    onApply(choice.template, choice.tiles);
    close(false);
  };
  return (
    <Dialog open={open} onOpenChange={close}>
      <DialogContent className={`${glassSheetClass} ${styles.dialog}`}
        title={pending ? `Replace this page with ${pending.template.name}?` : "Start from a template"}
        description={pending
          ? `Its ${replacing} ${replacing === 1 ? "tile is" : "tiles are"} swapped for ${pending.tiles.length}, linked to your own devices. You can undo it right after.`
          : "Each one is filled with your own devices. Anything it has no device for is left out."}>
        {pending ? (
          <div className={styles.confirm}>
            <TemplatePreview tiles={pending.tiles} />
            <div className={styles.actions}>
              <Button variant="ghost" onClick={() => setPending(null)}>Back</Button>
              <Button variant="danger" onClick={() => apply(pending)}>Replace {replacing} {replacing === 1 ? "tile" : "tiles"}</Button>
            </div>
          </div>
        ) : (
          <TemplateGrid choices={choices} onChoose={choice => replacing > 0 ? setPending(choice) : apply(choice)} />
        )}
      </DialogContent>
    </Dialog>
  );
}

/** Shown for a while after a template is applied, to put the page back as it was. */
export function UndoBar({ label, onUndo, onDismiss }: { label: string; onUndo: () => void; onDismiss: () => void }) {
  return (
    <div className={`${glassClass("pill")} ${styles.undoBar}`} role="status">
      <span className={styles.undoLabel}>{label}</span>
      <Button variant="secondary" onClick={onUndo}>Undo</Button>
      <Button variant="ghost" onClick={onDismiss}>Keep</Button>
    </div>
  );
}
