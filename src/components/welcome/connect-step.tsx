"use client";

import { CircleCheck } from "lucide-react";
import { useState, type FormEvent } from "react";
import { Alert } from "@/components/arc/alert/alert";
import { RadioCards } from "@/components/arc/radio-cards/radio-cards";
import { TextShimmer } from "@/components/arc/text-shimmer/text-shimmer";
import { HomeAssistantFields, MatterFields, homeAssistantSignIn } from "@/components/connections/integration-fields";
import { addIntegration } from "@/lib/actions";
import type { HomeSnapshot } from "@/lib/home";
import { INTEGRATION_LABELS, type IntegrationKind } from "@/lib/integrations/types";
import { StepActions, StepHeading, type StepNav } from "./step-actions";
import styles from "./welcome.module.css";

type Choice = "home-assistant" | "matter" | "later";
type Status = { kind: "idle" } | { kind: "connecting" } | { kind: "failed"; error: string };

const CHOICES = [
  { value: "home-assistant", label: "Home Assistant", description: "Everything it controls, with your rooms and names." },
  { value: "matter", label: "Matter server", description: "Matter devices directly, without Home Assistant." },
  { value: "later", label: "I'll do this later", description: "Start with weather, a calendar, and reminders." },
] satisfies { value: Choice; label: string; description: string }[];

const plural = (count: number) => `${count} ${count === 1 ? "device" : "devices"}`;

/** How many devices a connection just made brought in, from the home it now belongs to. */
async function devicesFrom(id: string) {
  const response = await fetch("/api/home", { cache: "no-store" }).catch(() => null);
  const home = response?.ok ? await response.json() as HomeSnapshot : null;
  return home?.integrations.find(item => item.id === id)?.deviceCount ?? null;
}

/** Connects Home Assistant or a Matter server, showing what really happened: connecting, connected, or why not. */
export function ConnectStep({ connections, onConnected, onBack, onSkip, onNext }: StepNav & { connections: { id: string; name: string; kind: IntegrationKind }[]; onConnected: () => void }) {
  const [choice, setChoice] = useState<Choice>("home-assistant");
  const [status, setStatus] = useState<Status>({ kind: "idle" });
  const [made, setMade] = useState<{ id: string; name: string; devices: number | null }[]>(connections.map(({ id, name }) => ({ id, name, devices: null })));

  const connect = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (choice === "later") return onSkip();
    const fields = new FormData(event.currentTarget);
    setStatus({ kind: "connecting" });
    if (choice === "home-assistant" && homeAssistantSignIn(fields, "/welcome")) return;
    const result = await addIntegration({ kind: choice, name: "", url: fields.get("url") ?? undefined, token: fields.get("token") ?? undefined });
    if (!result.ok) return setStatus({ kind: "failed", error: result.error });
    setMade(current => [...current, { id: result.id, name: INTEGRATION_LABELS[choice], devices: null }]);
    setStatus({ kind: "idle" });
    onConnected();
    const devices = await devicesFrom(result.id);
    setMade(current => current.map(item => item.id === result.id ? { ...item, devices } : item));
  };

  if (made.length) {
    return (
      <div className={styles.step}>
        <StepHeading title="Your home is connected" description="Hearth brought in what it found. You can add more connections in Settings." />
        <ul className={styles.connected}>
          {made.map(item => (
            <li key={item.id} className={styles.connection}>
              <CircleCheck size={18} strokeWidth={1.75} aria-hidden="true" className={styles.ok} />
              <span className={styles.chosenName}>{item.name}</span>
              <span className={styles.meta}>{item.devices === null ? "Connected" : `${plural(item.devices)} found`}</span>
            </li>
          ))}
        </ul>
        <StepActions onBack={onBack} onSkip={onSkip} onContinue={onNext} skippable={false} />
      </div>
    );
  }

  const connecting = status.kind === "connecting";
  return (
    <form className={styles.step} onSubmit={connect}>
      <StepHeading title="Connect your home" description="Hearth checks it works before saving. Tokens stay on this server." />
      <RadioCards aria-label="Connection" layout="list" value={choice} onValueChange={value => { setChoice(value as Choice); setStatus({ kind: "idle" }); }} options={CHOICES} disabled={connecting} />
      {choice === "home-assistant" && (
        <div className={styles.fields}>
          <HomeAssistantFields />
          <a href="/integrations/home-assistant" target="_blank" rel="noreferrer" className={styles.help}>How to connect Home Assistant</a>
        </div>
      )}
      {choice === "matter" && <div className={styles.fields}><MatterFields /></div>}
      {connecting && <TextShimmer className={styles.meta}>{`Connecting to ${INTEGRATION_LABELS[choice as IntegrationKind]}`}</TextShimmer>}
      <Alert tone="danger" title="Could not connect" open={status.kind === "failed"}>{status.kind === "failed" ? status.error : ""}</Alert>
      <StepActions onBack={onBack} onSkip={onSkip} label={choice === "later" ? "Continue" : status.kind === "failed" ? "Retry" : "Connect"} pending={connecting} skippable={choice !== "later"} />
    </form>
  );
}
