import "server-only";
import { and, eq, gt, isNull } from "drizzle-orm";
import type { CameraSource } from "@/lib/cameras/stream-relay";
import { awayOrigin, awaySettingKey, tailnetHost, tailnetOrigin, type TailnetHost } from "@/lib/away-address";
import { unsealOrNull } from "@/lib/crypto";
import { db } from "@/lib/db";
import { calendar, camera, integration, invite, membership, serverSetting, user as users } from "@/lib/db/schema";
import { getPreferences, streamRelayUrl } from "@/lib/home";
import { HomeAssistantProvider } from "@/lib/integrations/home-assistant";
import { createProvider, publicConfig, type IntegrationRow } from "@/lib/integrations/registry";
import type { HomeAccess } from "@/lib/household";
import { APP_REDIRECT_URI, webRedirectUri } from "@/lib/spotify/auth";
import { envClientId, spotifyLinkOf } from "@/lib/spotify/client";

function hostOf(url: string) {
  try {
    return new URL(url).host;
  } catch {
    return "Unknown address";
  }
}

const TAILSCALE_TTL_MS = 600_000;
const TAILSCALE_WAIT_MS = 4000;
const tailnetHosts = new Map<string, { at: number; found: TailnetHost | null }>();

async function tailnetHostOf(rows: IntegrationRow[]) {
  for (const row of rows) {
    const provider = createProvider(row);
    if (!(provider instanceof HomeAssistantProvider)) continue;
    const ip = await provider.tailscaleIp().catch(() => null);
    if (ip) return tailnetHost(ip);
  }
  return null;
}

/** The address that reaches this Hearth from anywhere on the home's tailnet, found through Home Assistant's network adapters and kept for a few minutes. */
async function detectedAway(homeId: string, rows: IntegrationRow[], opened: string) {
  const tailnet = tailnetOrigin(opened);
  if (tailnet) return tailnet;
  const homeAssistants = rows.filter(row => row.kind === "home-assistant");
  if (!homeAssistants.length) return null;
  const cached = tailnetHosts.get(homeId);
  const found = cached && Date.now() - cached.at < TAILSCALE_TTL_MS ? cached.found : await Promise.race([
    tailnetHostOf(homeAssistants).then(host => {
      tailnetHosts.set(homeId, { at: Date.now(), found: host });
      return host;
    }),
    new Promise<null>(resolve => setTimeout(resolve, TAILSCALE_WAIT_MS, null)),
  ]);
  return found && awayOrigin(found, opened);
}

/** Everything the settings page shows, for the page itself and for the native app. `opened` is the address Hearth was reached at. */
export async function settingsData(home: HomeAccess, opened: string) {
  const homeId = home.homeId;
  const owner = home.role === "owner";
  const [integrations, cameras, relayUrl, calendars, preferences, spotify] = await Promise.all([
    db.select().from(integration).where(eq(integration.userId, homeId)).orderBy(integration.createdAt),
    db.select().from(camera).where(eq(camera.userId, homeId)).orderBy(camera.createdAt),
    streamRelayUrl(homeId),
    db.select().from(calendar).where(eq(calendar.userId, homeId)).orderBy(calendar.createdAt),
    getPreferences(homeId),
    spotifyLinkOf(homeId),
  ]);
  const [members, invites] = owner ? await Promise.all([
    db.select({ id: membership.memberId, role: membership.role, pages: membership.pages, name: users.name, email: users.email }).from(membership).innerJoin(users, eq(users.id, membership.memberId)).where(eq(membership.ownerId, homeId)),
    db.select({ code: invite.code, role: invite.role, expiresAt: invite.expiresAt }).from(invite).where(and(eq(invite.ownerId, homeId), isNull(invite.usedBy), gt(invite.expiresAt, new Date()))),
  ]) : [[], []];
  const [detected, saved] = await Promise.all([
    detectedAway(homeId, integrations, opened),
    db.query.serverSetting.findFirst({ where: eq(serverSetting.key, awaySettingKey(homeId)) }),
  ]);
  const away = typeof saved?.value === "string" ? saved.value : detected;
  const webRedirect = webRedirectUri(opened, away);
  return {
    role: owner ? "owner" as const : "member" as const,
    ownerName: home.ownerName,
    integrations: integrations.map(row => ({ id: row.id, name: row.name, kind: row.kind, ...publicConfig(row) })),
    cameras: cameras.map(row => ({ id: row.id, name: row.name, host: hostOf(unsealOrNull<CameraSource>(row.source)?.url ?? "") })),
    relayUrl,
    homeAssistants: integrations.filter(row => row.kind === "home-assistant").map(row => ({ id: row.id, name: row.name })),
    calendars: calendars.map(row => ({ id: row.id, name: row.name, color: row.color, host: hostOf(unsealOrNull<string>(row.url) ?? "") })),
    members,
    invites: invites.map(item => ({ ...item, expiresAt: item.expiresAt.toISOString() })),
    pages: preferences.pages.map(page => ({ id: page.id, name: page.name })),
    security: { method: preferences.security.method, hasPin: Boolean(preferences.security.hash) },
    alerts: preferences.alerts,
    shareBackground: preferences.shareBackground,
    awayAddress: away,
    awayDetected: detected,
    spotify: {
      clientId: spotify?.clientId ?? "", fromEnv: Boolean(envClientId()), account: spotify?.account ?? null, linked: Boolean(spotify?.refreshToken),
      redirectUri: APP_REDIRECT_URI, webRedirectUri: webRedirect, openedAt: webRedirect && new URL(webRedirect).origin !== new URL(opened).origin ? opened : null,
    },
  };
}
