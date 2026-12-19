import type { Metadata } from "next";
import { headers } from "next/headers";
import { AccountSection } from "@/components/connections/account-section";
import { AlertsSection } from "@/components/connections/alerts-section";
import { AppearanceSection } from "@/components/connections/appearance-section";
import { BackupSection } from "@/components/connections/backup-section";
import { BedtimeSection } from "@/components/connections/bedtime-section";
import { HouseholdSection } from "@/components/connections/household-section";
import { CalendarsSection } from "@/components/connections/calendars-section";
import { CamerasSection } from "@/components/connections/cameras-section";
import { IntegrationsSection } from "@/components/connections/integrations-section";
import { RoomsSection } from "@/components/connections/rooms-section";
import { SecuritySection } from "@/components/connections/security-section";
import { SettingsShell } from "@/components/connections/settings-shell";
import { SpotifySection, type SpotifySettings } from "@/components/connections/spotify-section";
import { WallSection } from "@/components/connections/wall-section";
import styles from "@/components/connections/connections.module.css";
import { webhookToken } from "@/lib/crypto";
import { requireHome } from "@/lib/session";
import { settingsData } from "@/lib/settings-data";

export const metadata: Metadata = { title: "Settings" };

const OUTCOMES: Record<string, SpotifySettings["outcome"]> = {
  connected: { tone: "success", title: "Spotify is connected", text: "Open the music player's library to find your playlists and recent plays." },
  denied: { tone: "danger", title: "Spotify was not allowed", text: "Spotify was not allowed to share your library. Connect again and choose Agree." },
  expired: { tone: "danger", title: "That sign in ran out", text: "It took too long or came back to another Hearth. Connect again from here." },
  client: { tone: "danger", title: "Add a Client ID first", text: "Paste your Spotify app's Client ID in step 2, then connect." },
  insecure: { tone: "danger", title: "Connect from the Hearth app", text: "Spotify only sends people back to an https address, so connect Spotify in the Hearth app's Settings." },
};

async function openedAt() {
  const list = await headers();
  return `${list.get("x-forwarded-proto") ?? "http"}://${list.get("x-forwarded-host") ?? list.get("host")}`;
}

export default async function ConnectionsPage({ searchParams }: PageProps<"/settings">) {
  const home = await requireHome("member");
  const { user } = home;
  const opened = await openedAt();
  const [data, query] = await Promise.all([settingsData(home, opened), searchParams]);
  const { integrations, cameras, relayUrl, homeAssistants, calendars, members, invites, pages, security, alerts, shareBackground, spotify } = data;
  const owner = data.role === "owner";
  const webhook = owner && homeAssistants.length ? { url: `${opened}/api/v1/hooks/state`, token: webhookToken(home.homeId) } : null;
  const outcome = typeof query.spotify === "string" ? OUTCOMES[query.spotify] ?? { tone: "danger" as const, title: "Spotify did not connect", text: typeof query.reason === "string" ? query.reason : "Spotify did not finish signing in. Try again." } : null;
  const spotifySettings: SpotifySettings = { ...spotify, outcome };

  return (
    <div className={styles.page}>
      <SettingsShell heading="Settings" groups={[
        { title: "Your home", description: "Your devices, rooms, and safety.", items: [
          ...(owner ? [{ id: "connections" as const, label: "Connections", summary: integrations.length ? integrations.map(row => row.name).join(", ") : "Nothing connected yet" }] : []),
          { id: "rooms", label: "Rooms", summary: "Names and order" },
          { id: "security", label: "Doors and alarm", summary: security.method === "pin" ? "Opened with the household PIN" : "Opened with a hold" },
          { id: "bedtime", label: "Good night", summary: "What one hold does at night" },
        ] },
        { title: "This screen", description: "How Hearth looks and behaves here.", items: [
          { id: "appearance", label: "Appearance", summary: "Theme, background, and sounds" },
          { id: "backup", label: "Back up and restore", summary: "Your pages in one file" },
          { id: "wall", label: "Wall tablet", summary: "A screen that stays on the wall" },
          { id: "alerts", label: "Alerts", summary: "Notifications on this device" },
        ] },
        { title: "Extras", description: "Music, calendars, and cameras.", items: [
          ...(owner ? [{ id: "spotify" as const, label: "Spotify", summary: spotifySettings.linked ? `Signed in${spotifySettings.account ? ` as ${spotifySettings.account}` : ""}` : "Not connected" }] : []),
          { id: "calendars", label: "Calendars", summary: calendars.length ? `${calendars.length} ${calendars.length === 1 ? "calendar" : "calendars"}` : "None added" },
          ...(owner ? [{ id: "cameras" as const, label: "Cameras", summary: cameras.length ? `${cameras.length} ${cameras.length === 1 ? "camera" : "cameras"}` : "None added" }] : []),
        ] },
        { title: "People", description: "Your household and account.", items: [
          { id: "household", label: "Household", summary: owner ? (members.length ? `You and ${members.length} ${members.length === 1 ? "other" : "others"}` : "Just you") : `${home.ownerName}'s home` },
          { id: "account", label: "Account", summary: user.email },
        ] },
      ]}>
      {owner && <IntegrationsSection integrations={integrations} webhook={webhook} />}
      <HouseholdSection role={owner ? "owner" : "member"} ownerName={home.ownerName} members={members} invites={invites} pages={pages} />
      <RoomsSection />
      <AlertsSection alerts={alerts} />
      <SecuritySection method={security.method} hasPin={security.hasPin} owner={owner} />
      <BedtimeSection owner={owner} />
      {owner && <CamerasSection cameras={cameras} relayUrl={relayUrl}
        homeAssistants={homeAssistants} />}
      {owner && <SpotifySection settings={spotifySettings} />}
      <CalendarsSection calendars={calendars} />
      <AppearanceSection pages={pages} owner={owner} shareBackground={shareBackground} />
      <BackupSection />
      <WallSection />
      <AccountSection user={{ name: user.name, email: user.email }} server={opened} away={{ address: data.awayAddress, detected: data.awayDetected, owner }} />
      </SettingsShell>
    </div>
  );
}
