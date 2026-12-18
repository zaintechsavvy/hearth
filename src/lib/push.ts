import "server-only";
import { and, eq, inArray } from "drizzle-orm";
import webpush from "web-push";
import { alertPayload, apnsConfig, isGone, sendApns, type AlertMessage } from "@/lib/apns";
import { seal, unseal, unsealOrNull } from "@/lib/crypto";
import { db } from "@/lib/db";
import { apnsDevice, membership, pushSubscription, serverSecret } from "@/lib/db/schema";

const KEY = "vapid";
const SUBJECT = process.env.PUSH_CONTACT ?? "mailto:hearth@localhost";

export interface PushMessage extends AlertMessage {
  /** Notifications with the same tag replace each other instead of stacking. */
  tag?: string;
  url?: string;
}

const registry = globalThis as unknown as { hearthVapid?: Promise<{ publicKey: string; privateKey: string }> };

/** This server's Web Push keys, made on first use and kept sealed, so subscriptions survive restarts. */
export function vapidKeys() {
  return registry.hearthVapid ??= (async () => {
    const row = await db.query.serverSecret.findFirst({ where: eq(serverSecret.key, KEY) });
    const kept = row && unsealOrNull<{ publicKey: string; privateKey: string }>(row.value);
    if (kept) return kept;
    const keys = webpush.generateVAPIDKeys();
    if (row) {
      await db.update(serverSecret).set({ value: seal(keys) }).where(eq(serverSecret.key, KEY));
      return keys;
    }
    await db.insert(serverSecret).values({ key: KEY, value: seal(keys) }).onConflictDoNothing();
    const saved = await db.query.serverSecret.findFirst({ where: eq(serverSecret.key, KEY) });
    return saved ? unseal<{ publicKey: string; privateKey: string }>(saved.value) : keys;
  })();
}

/**
 * Sends to every browser and iPhone anyone living in the home turned alerts on for, and forgets the ones the push
 * service says are gone. iPhones get it through APNs only when the server has an Apple key. Guests get none.
 */
export async function sendPush(homeId: string, message: PushMessage) {
  const members = await db.select({ id: membership.memberId }).from(membership).where(and(eq(membership.ownerId, homeId), eq(membership.role, "member")));
  const people = [homeId, ...members.map(member => member.id)];
  const [subscriptions, phones] = await Promise.all([webPush(people, message), sendToPhones(people, message)]);
  return subscriptions + phones;
}

async function sendToPhones(people: string[], message: PushMessage) {
  const config = apnsConfig();
  if (!config) return 0;
  const devices = await db.select().from(apnsDevice).where(inArray(apnsDevice.userId, people));
  const results = await Promise.all(devices.map(async device => {
    const result = await sendApns(config, { token: device.token, environment: device.environment, type: "alert", payload: alertPayload(message), collapseId: message.tag });
    if (isGone(result)) await db.delete(apnsDevice).where(eq(apnsDevice.token, device.token));
    else if (result.status !== 200) console.error(`APNs refused an alert: ${result.status} ${result.reason ?? ""}`);
    return result.status === 200;
  }));
  return results.filter(Boolean).length;
}

async function webPush(people: string[], message: PushMessage) {
  const subscriptions = await db.select().from(pushSubscription).where(inArray(pushSubscription.userId, people));
  if (subscriptions.length === 0) return 0;
  const { publicKey, privateKey } = await vapidKeys();
  let delivered = 0;
  await Promise.all(subscriptions.map(async subscription => {
    try {
      await webpush.sendNotification(
        { endpoint: subscription.endpoint, keys: { p256dh: subscription.p256dh, auth: subscription.auth } },
        JSON.stringify(message),
        { vapidDetails: { subject: SUBJECT, publicKey, privateKey }, TTL: 600, urgency: "high", topic: message.tag?.replace(/[^A-Za-z0-9_-]/g, "").slice(0, 32) || undefined },
      );
      delivered += 1;
    } catch (error) {
      const status = (error as { statusCode?: number }).statusCode;
      if (status === 404 || status === 410) await db.delete(pushSubscription).where(eq(pushSubscription.endpoint, subscription.endpoint));
      else console.error("Could not send an alert", error);
    }
  }));
  return delivered;
}
