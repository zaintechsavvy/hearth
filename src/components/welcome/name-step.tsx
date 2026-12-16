"use client";

import { useState, useSyncExternalStore, type FormEvent } from "react";
import { Alert } from "@/components/arc/alert/alert";
import { Input } from "@/components/arc/input/input";
import { authClient } from "@/lib/auth-client";
import { greetingWords } from "@/lib/welcome";
import { StepActions, StepHeading, type StepNav } from "./step-actions";
import styles from "./welcome.module.css";

const subscribeNever = () => () => {};

/** The one question about the person: their name, with the greeting it makes shown as they type. */
export function NameStep({ initial, onBack, onSkip, onNext }: StepNav & { initial: string }) {
  const [name, setName] = useState(initial);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const hour = useSyncExternalStore(subscribeNever, () => new Date().getHours(), () => null);
  const first = name.trim().split(/\s+/)[0];

  const save = async (event: FormEvent) => {
    event.preventDefault();
    const next = name.trim();
    if (next === initial) return onNext();
    setPending(true);
    setError(null);
    const { error } = await authClient.updateUser({ name: next });
    setPending(false);
    if (error) return setError(error.message ?? "Your name was not saved. Try again.");
    onNext();
  };

  return (
    <form className={styles.step} onSubmit={save}>
      <StepHeading title="What should we call you?" description="Hearth greets you by name. You can change it later in Settings." />
      <p className={styles.greeting} aria-live="polite">{hour === null ? "Welcome home" : greetingWords(hour)}{first && `, ${first}`}</p>
      <Input label="Your name" name="name" value={name} onChange={event => setName(event.target.value)} autoComplete="name" maxLength={60} required autoFocus />
      <Alert tone="danger" title="Could not save your name" open={Boolean(error)}>{error ?? ""}</Alert>
      <StepActions onBack={onBack} onSkip={onSkip} pending={pending} disabled={!name.trim()} />
    </form>
  );
}
