"use client";

import { useState, type FormEvent } from "react";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import { Dialog, DialogClose, DialogContent } from "@/components/arc/dialog/dialog";
import { Input } from "@/components/arc/input/input";
import { PasswordField } from "@/components/arc/password-field/password-field";
import { RadioCards } from "@/components/arc/radio-cards/radio-cards";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { addIntegration } from "@/lib/actions";
import type { IntegrationKind } from "@/lib/integrations/types";
import { glassSheetClass } from "@/components/glass/glass";
import styles from "./connections.module.css";
import { HomeAssistantFields, MatterFields, homeAssistantSignIn } from "./integration-fields";

const KINDS = [
  { value: "home-assistant", label: "Home Assistant", description: "Lights, switches, fans, and climate through the REST API." },
  { value: "matter", label: "Matter server", description: "Talk to Matter devices directly. The Home Assistant Matter add-on runs one." },
  { value: "frigate", label: "Frigate", description: "Cameras and what they detected, from a Frigate NVR." },
  { value: "jellyfin", label: "Jellyfin", description: "Your music library in the music player, played on your speakers." },
  { value: "demo", label: "Demo home", description: "Simulated devices to explore Hearth without hardware." },
] satisfies { value: IntegrationKind; label: string; description: string }[];

interface AddIntegrationDialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onAdded: () => void;
}

export function AddIntegrationDialog({ open, onOpenChange, onAdded }: AddIntegrationDialogProps) {
  const [kind, setKind] = useState<IntegrationKind>("home-assistant");
  const [signIn, setSignIn] = useState<"key" | "password">("key");
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    setPending(true);
    setError(null);
    if (kind === "home-assistant" && homeAssistantSignIn(form, "/settings#connections")) return;
    const field = (name: string) => form.get(name) ?? undefined;
    const result = await addIntegration({ kind, name: String(form.get("name") ?? ""), url: field("url"), token: field("token"), apiKey: field("apiKey"), username: field("username"), password: field("password") });
    setPending(false);
    if (!result.ok) return setError(result.error);
    onOpenChange(false);
    onAdded();
  }

  return (
    <Dialog open={open} onOpenChange={next => { onOpenChange(next); if (!next) setError(null); }}>
      <DialogContent className={glassSheetClass} title="Add a connection" description="Hearth checks the connection before saving it.">
        <form className={styles.form} onSubmit={submit}>
          <RadioCards aria-label="Connection type" layout="list" value={kind} onValueChange={value => { setKind(value as IntegrationKind); setError(null); }} options={KINDS} />
          <Input label="Name" name="name" placeholder={KINDS.find(item => item.value === kind)?.label} autoComplete="off" />
          {kind === "home-assistant" && <HomeAssistantFields />}
          {kind === "matter" && <MatterFields />}
          {kind === "frigate" && (
            <>
              <Input key="frigate-url" label="Address" name="url" type="url" placeholder="http://frigate.local:5000" required autoComplete="off" description="Port 5000 needs no sign in. On the authenticated port, usually 8971, add a username and password or a token." />
              <Input label="Username" name="username" autoComplete="off" />
              <PasswordField label="Password" name="password" autoComplete="off" />
              <PasswordField label="Token" name="token" autoComplete="off" description="Instead of a username and password: a token Frigate accepts as a bearer token." />
            </>
          )}
          {kind === "jellyfin" && (
            <>
              <Input key="jellyfin-url" label="Address" name="url" type="url" placeholder="http://jellyfin.local:8096" required autoComplete="off" />
              <SegmentedControl label="Sign in with" value={signIn} onValueChange={value => setSignIn(value as "key" | "password")} options={[{ value: "key", label: "API key" }, { value: "password", label: "Username and password" }]} />
              {signIn === "key" ? (
                <PasswordField key="jellyfin-key" label="API key" name="apiKey" required autoComplete="off" description="In Jellyfin, open the Dashboard, then API Keys, then add one for Hearth." />
              ) : (
                <>
                  <Input key="jellyfin-user" label="Username" name="username" required autoComplete="off" />
                  <PasswordField key="jellyfin-password" label="Password" name="password" autoComplete="off" description="Hearth keeps only the sign in Jellyfin gives back, never the password." />
                </>
              )}
            </>
          )}
          <Alert tone="danger" title="Could not connect" open={Boolean(error)}>{error ?? ""}</Alert>
          <div className={styles.formActions}>
            <DialogClose asChild><Button type="button" variant="ghost">Cancel</Button></DialogClose>
            <Button type="submit" loading={pending}>{kind === "demo" ? "Add demo home" : "Connect"}</Button>
          </div>
        </form>
      </DialogContent>
    </Dialog>
  );
}
