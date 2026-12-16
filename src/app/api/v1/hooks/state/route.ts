import { NextResponse } from "next/server";
import { z } from "zod";
import { webhookHome } from "@/lib/crypto";
import { parseDeviceId, type Device } from "@/lib/devices/types";
import { syncLiveActivities } from "@/lib/live-activities";
import { latestDevices, monitorRunning, nudge } from "@/lib/monitor/monitor";
import { lookAtHome } from "@/lib/monitor/sweep";

export const maxDuration = 30;

const change = z.object({ entity_id: z.string().regex(/^[a-z0-9_]+\.[a-z0-9_]+$/), state: z.string().max(255).optional() });

const following = (devices: Iterable<Device>, entityId: string) => [...devices].filter(device => parseDeviceId(device.id)?.nativeId === entityId);

/**
 * Home Assistant tells Hearth an entity changed: `{ entity_id, state }` with `Authorization: Bearer <token>` from
 * Settings, Connections. Hearth looks at the home, logs and alerts what changed, and pushes to the Live Activities
 * following that entity. Where a monitor already watches the home, it only asks for a look sooner.
 */
export async function POST(request: Request) {
  const token = request.headers.get("authorization")?.match(/^Bearer\s+(\S+)$/i)?.[1];
  const homeId = token ? webhookHome(token) : null;
  if (!homeId) return NextResponse.json({ error: "That webhook token is not valid. Copy it again from Settings, Connections." }, { status: 401 });
  const parsed = change.safeParse(await request.json().catch(() => null));
  if (!parsed.success) return NextResponse.json({ error: "Send { entity_id, state } as JSON." }, { status: 400 });
  const { entity_id: entityId, state } = parsed.data;
  if (monitorRunning()) {
    nudge(homeId);
    return NextResponse.json({ entity_id: entityId, state, devices: following(latestDevices(homeId)?.values() ?? [], entityId).map(device => device.id) }, { status: 202 });
  }
  const home = await lookAtHome(homeId);
  const devices = following(home.devices, entityId);
  await syncLiveActivities(homeId, devices);
  return NextResponse.json({ entity_id: entityId, state, devices: devices.map(device => device.id) });
}
