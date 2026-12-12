"use client";

import { Download, Upload } from "lucide-react";
import { useRef, useState } from "react";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { Glass } from "@/components/glass/glass";
import { layoutExportSchema, summarize, type ImportMode } from "@/lib/dashboard/backup";
import styles from "./connections.module.css";
import { SettingsSection } from "./settings-section";

const readFile = async (file: File) => {
  try {
    return layoutExportSchema.safeParse(JSON.parse(await file.text()));
  } catch {
    return null;
  }
};

const download = () => Object.assign(document.createElement("a"), { href: "/api/v1/layout/export", download: "" }).click();

/** Saves the home's pages and background to a file, and brings a file back in place of the pages or beside them. */
export function BackupSection() {
  const picker = useRef<HTMLInputElement>(null);
  const [picked, setPicked] = useState<{ file: unknown; summary: string } | null>(null);
  const [mode, setMode] = useState<ImportMode>("replace");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const choose = async (file: File | undefined) => {
    if (!file) return;
    const parsed = await readFile(file);
    setError(parsed?.success ? null : "That file is not a Hearth layout export.");
    setPicked(parsed?.success ? { file: parsed.data, summary: summarize(parsed.data) } : null);
  };

  const run = async () => {
    if (!picked) return;
    setBusy(true);
    const response = await fetch("/api/v1/layout/import", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ file: picked.file, mode }) }).catch(() => null);
    const body = await response?.json().catch(() => null) as { error?: string } | null;
    if (response?.ok) return location.reload();
    setBusy(false);
    setError(body?.error ?? "Hearth did not answer. Try again.");
  };

  return (
    <SettingsSection id="backup" title="Back up and restore" description={<>Your pages, their tiles, and your background, in one file.</>}>
      <Glass shape="panel" className={styles.group}>
        <div className={styles.row}>
          <Download className={styles.rowIcon} size={20} strokeWidth={1.75} aria-hidden="true" />
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Export</span>
            <span className={styles.rowMeta}>Leaves out connections, passwords, and people.</span>
          </div>
          <div className={styles.rowActions}><Button variant="secondary" onClick={download}>Export</Button></div>
        </div>
        <div className={styles.row}>
          <Upload className={styles.rowIcon} size={20} strokeWidth={1.75} aria-hidden="true" />
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Import</span>
            <span className={styles.rowMeta}>{picked ? `${picked.summary}. Tiles for devices this home lacks wait to be linked.` : "A file exported from Hearth."}</span>
          </div>
          <div className={styles.rowActions}><Button variant="secondary" onClick={() => picker.current?.click()}>Choose file</Button></div>
          <input ref={picker} type="file" accept="application/json,.json" hidden onChange={event => { void choose(event.target.files?.[0]); event.target.value = ""; }} />
        </div>
        {picked && (
          <div className={styles.row}>
            <SegmentedControl label="Import" value={mode} onValueChange={value => setMode(value as ImportMode)}
              options={[{ value: "replace", label: "Replace all" }, { value: "add", label: "Add as new pages" }]} />
            <div className={styles.rowActions}>
              <Button variant="ghost" onClick={() => setPicked(null)}>Cancel</Button>
              <Button onClick={() => void run()} loading={busy}>Import</Button>
            </div>
          </div>
        )}
      </Glass>
      <Alert tone="danger" title="Nothing was imported" open={Boolean(error)}>{error ?? ""}</Alert>
    </SettingsSection>
  );
}
