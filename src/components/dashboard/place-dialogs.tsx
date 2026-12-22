"use client";

import { LayoutGrid, Sofa } from "lucide-react";
import { useState, type FormEvent, type ReactNode } from "react";
import { Button } from "@/components/arc/button/button";
import { Dialog, DialogClose, DialogContent } from "@/components/arc/dialog/dialog";
import { Input } from "@/components/arc/input/input";
import { RadioCards } from "@/components/arc/radio-cards/radio-cards";
import { glassSheetClass } from "@/components/glass/glass";
import type { ActionResult } from "@/lib/action-helpers";
import type { Place, PlaceKind } from "@/lib/dashboard/places";
import styles from "./place-dialogs.module.css";

export type PlaceDialog = { type: "new" } | { type: "rename"; place: Place } | { type: "remove"; place: Place };

interface PlaceDialogsProps {
  dialog: PlaceDialog | null;
  onClose: () => void;
  onAdd: (kind: PlaceKind, name: string) => Promise<ActionResult>;
  onRename: (place: Place, name: string) => Promise<ActionResult>;
  onRemove: (place: Place) => Promise<ActionResult>;
}

const KINDS = [
  { value: "page", label: "Page", description: "Tiles you arrange yourself.", icon: <LayoutGrid size={18} strokeWidth={1.75} /> },
  { value: "room", label: "Room", description: "Its devices' tiles, from every page.", icon: <Sofa size={18} strokeWidth={1.75} /> },
] satisfies { value: PlaceKind; label: string; description: string; icon: ReactNode }[];
const PLACEHOLDER: Record<PlaceKind, string> = { page: "Night, Wall tablet, Kids", room: "Kitchen, Office, Nursery" };
const MAX_LENGTH: Record<PlaceKind, number> = { page: 30, room: 40 };

/** Adding, renaming, and deleting places, asked for from the dashboard's menu. */
export function PlaceDialogs({ dialog, onClose, onAdd, onRename, onRemove }: PlaceDialogsProps) {
  // The last one asked for stays on screen while the dialog animates out.
  const [shown, setShown] = useState(dialog);
  if (dialog && dialog !== shown) setShown(dialog);
  const current = dialog ?? shown;
  const title = !current ? "" : current.type === "new" ? "New place" : current.type === "rename" ? `Rename ${current.place.name}`
    : `${current.place.kind === "page" ? "Delete" : "Remove"} ${current.place.name}?`;
  const description = current?.type === "remove" ? (current.place.kind === "page" ? "Its tiles go with it." : "Its devices move to no room. Tiles stay put.") : undefined;
  return (
    <Dialog open={dialog !== null} onOpenChange={open => !open && onClose()}>
      <DialogContent className={glassSheetClass} title={title} description={description}>
        {current?.type === "new" && <NewPlace onAdd={onAdd} onDone={onClose} />}
        {current?.type === "rename" && <RenamePlace place={current.place} onRename={onRename} onDone={onClose} />}
        {current?.type === "remove" && <RemovePlace place={current.place} onRemove={onRemove} onDone={onClose} />}
      </DialogContent>
    </Dialog>
  );
}

function useSubmit(run: () => Promise<ActionResult>, onDone: () => void) {
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const submit = async (event?: FormEvent) => {
    event?.preventDefault();
    setPending(true);
    const result = await run();
    setPending(false);
    if (!result.ok) return setError(result.error);
    onDone();
  };
  return { pending, error, setError, submit };
}

function NewPlace({ onAdd, onDone }: { onAdd: PlaceDialogsProps["onAdd"]; onDone: () => void }) {
  const [kind, setKind] = useState<PlaceKind>("page");
  const [name, setName] = useState("");
  const { pending, error, setError, submit } = useSubmit(() => onAdd(kind, name.trim()), onDone);
  return (
    <form className={styles.form} onSubmit={submit}>
      <RadioCards aria-label="Kind of place" layout="list" value={kind} onValueChange={value => { setKind(value as PlaceKind); setError(null); }} options={KINDS} />
      <Input label="Name" value={name} onChange={event => { setName(event.target.value); setError(null); }} placeholder={PLACEHOLDER[kind]} maxLength={MAX_LENGTH[kind]} autoComplete="off" error={error ?? undefined} />
      <div className={styles.actions}>
        <DialogClose asChild><Button type="button" variant="ghost">Cancel</Button></DialogClose>
        <Button type="submit" loading={pending} disabled={!name.trim()}>{kind === "page" ? "Add page" : "Add room"}</Button>
      </div>
    </form>
  );
}

function RenamePlace({ place, onRename, onDone }: { place: Place; onRename: PlaceDialogsProps["onRename"]; onDone: () => void }) {
  const [name, setName] = useState(place.name);
  const trimmed = name.trim();
  const { pending, error, setError, submit } = useSubmit(() => trimmed === place.name ? Promise.resolve({ ok: true }) : onRename(place, trimmed), onDone);
  return (
    <form className={styles.form} onSubmit={submit}>
      <Input label="Name" value={name} onChange={event => { setName(event.target.value); setError(null); }} placeholder={PLACEHOLDER[place.kind]} maxLength={MAX_LENGTH[place.kind]} autoComplete="off" autoFocus error={error ?? undefined} />
      <div className={styles.actions}>
        <DialogClose asChild><Button type="button" variant="ghost">Cancel</Button></DialogClose>
        <Button type="submit" loading={pending} disabled={!trimmed}>Save</Button>
      </div>
    </form>
  );
}

function RemovePlace({ place, onRemove, onDone }: { place: Place; onRemove: PlaceDialogsProps["onRemove"]; onDone: () => void }) {
  const { pending, error, submit } = useSubmit(() => onRemove(place), onDone);
  return (
    <div className={styles.form}>
      {error && <p className={styles.error} role="alert">{error}</p>}
      <div className={styles.actions}>
        <DialogClose asChild><Button type="button" variant="ghost">Cancel</Button></DialogClose>
        <Button variant="danger" loading={pending} onClick={() => void submit()}>{place.kind === "page" ? "Delete page" : "Remove room"}</Button>
      </div>
    </div>
  );
}
