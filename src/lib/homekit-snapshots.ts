import "server-only";
import { and, eq } from "drizzle-orm";
import { db } from "@/lib/db";
import { homekitSnapshot } from "@/lib/db/schema";

export const MAX_SNAPSHOT_BYTES = 600 * 1024;
/** An accessory UUID as HomeKit spells it, or a demo camera's id such as `sample-garden`. */
export const HOMEKIT_CAMERA_ID = /^[\w-]{1,100}$/;

/** Keeps only the latest picture of each camera. */
export async function saveHomeKitSnapshot(homeId: string, cameraId: string, image: Uint8Array) {
  const takenAt = new Date();
  await db.insert(homekitSnapshot).values({ homeId, cameraId, image, takenAt })
    .onConflictDoUpdate({ target: [homekitSnapshot.homeId, homekitSnapshot.cameraId], set: { image, takenAt } });
  return takenAt;
}

export async function readHomeKitSnapshot(homeId: string, cameraId: string) {
  return db.query.homekitSnapshot.findFirst({ where: and(eq(homekitSnapshot.homeId, homeId), eq(homekitSnapshot.cameraId, cameraId)) });
}

/** When each camera's latest picture was taken, by camera id, without the pictures. */
export async function homeKitSnapshotTimes(homeId: string): Promise<Record<string, string>> {
  const rows = await db.select({ cameraId: homekitSnapshot.cameraId, takenAt: homekitSnapshot.takenAt }).from(homekitSnapshot).where(eq(homekitSnapshot.homeId, homeId));
  return Object.fromEntries(rows.map(row => [row.cameraId, row.takenAt.toISOString()]));
}
