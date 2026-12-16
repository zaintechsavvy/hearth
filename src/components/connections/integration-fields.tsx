import { Input } from "@/components/arc/input/input";
import { PasswordField } from "@/components/arc/password-field/password-field";

/** Home Assistant's address and token, as `addIntegration` reads them from a form. */
export function HomeAssistantFields() {
  return (
    <>
      <Input key="ha-url" label="Address" name="url" type="url" placeholder="http://homeassistant.local:8123" required autoComplete="off" />
      <PasswordField label="Long-lived access token" name="token" required autoComplete="off" description="In Home Assistant, open your profile, then Security, then Create token." />
    </>
  );
}

export function MatterFields() {
  return (
    <Input key="matter-url" label="Matter server address" name="url" placeholder="ws://homeassistant.local:5580/ws" required autoComplete="off" description="Home Assistant users: in Settings, Apps, Matter Server, Configuration, show disabled ports and set 5580. Devices it controls already appear through Home Assistant, so connect one or the other to avoid seeing them twice." />
  );
}
