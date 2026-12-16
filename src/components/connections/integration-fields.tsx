"use client";

import { useState } from "react";
import { Input } from "@/components/arc/input/input";
import { PasswordField } from "@/components/arc/password-field/password-field";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";

/** Home Assistant's address, and either its own sign in or a long-lived token, as `addIntegration` and `homeAssistantSignIn` read them from a form. */
export function HomeAssistantFields() {
  const [method, setMethod] = useState<"sign-in" | "token">("sign-in");
  return (
    <>
      <Input key="ha-url" label="Address" name="url" type="url" placeholder="http://homeassistant.local:8123" required autoComplete="off" />
      <SegmentedControl label="Connect with" value={method} onValueChange={value => setMethod(value as "sign-in" | "token")} options={[{ value: "sign-in", label: "Home Assistant sign in" }, { value: "token", label: "Access token" }]} />
      <input type="hidden" name="haMethod" value={method} />
      {method === "token" && <PasswordField label="Long-lived access token" name="token" required autoComplete="off" description="In Home Assistant, open your profile, then Security, then Create token." />}
    </>
  );
}

/** Sends the browser to sign in to Home Assistant when the form chose that, answering whether it did. */
export function homeAssistantSignIn(form: FormData, next: string) {
  if (form.get("haMethod") !== "sign-in") return false;
  window.location.assign(new URL(`/api/integrations/home-assistant/start?${new URLSearchParams({ url: String(form.get("url") ?? ""), name: String(form.get("name") ?? ""), next })}`, window.location.origin));
  return true;
}

export function MatterFields() {
  return (
    <Input key="matter-url" label="Matter server address" name="url" placeholder="ws://homeassistant.local:5580/ws" required autoComplete="off" description="Home Assistant users: in Settings, Apps, Matter Server, Configuration, show disabled ports and set 5580. Devices it controls already appear through Home Assistant, so connect one or the other to avoid seeing them twice." />
  );
}
