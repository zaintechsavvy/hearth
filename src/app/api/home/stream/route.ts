import { eq } from "drizzle-orm";
import { db } from "@/lib/db";
import { integration } from "@/lib/db/schema";
import { loadHome, type HomeSnapshot } from "@/lib/home";
import { guestView } from "@/lib/household";
import { createProvider } from "@/lib/integrations/registry";
import { activityTopic, integrationTopic, listen, userTopic } from "@/lib/live/bus";
import { getHome } from "@/lib/session";
import { isServerless } from "@/lib/setup-check";
import { LIGHT, lightRefusal } from "@/lib/light-mode";
import { logSeenChanges } from "@/lib/monitor/activity";
import { recordSnapshot } from "@/lib/monitor/recorder";
import type { Device } from "@/lib/devices/types";

export const dynamic = "force-dynamic";
export const maxDuration = 300;

/** On Vercel each rebuild is billed CPU, so a burst of pushed changes waits a little longer to become one message. */
const THROTTLE_MS = process.env.VERCEL ? 1000 : 150;
/** A ping the browser can see, unlike a comment, so a waking screen can tell a live stream from one that died. */
const HEARTBEAT_MS = 15_000;
/** On serverless hosts the stream ends itself just inside the platform's limit; the browser reconnects in three seconds. */
const SERVERLESS_LIFETIME_MS = 285_000;

/**
 * Server-Sent Events: a snapshot on connect, then a new one whenever an integration pushes a change, a command
 * runs, or settings change. Snapshots are throttled so a burst of updates becomes one message. An `activity` event says
 * a line was written to Activity, which a snapshot sent earlier could not show yet.
 */
export async function GET(request: Request) {
  if (LIGHT) return lightRefusal();
  const home = await getHome();
  if (!home) return new Response("Sign in to continue.", { status: 401 });

  const view = (snapshot: HomeSnapshot) => home.role === "guest" ? guestView(snapshot, home.pages ?? []) : snapshot;
  const encoder = new TextEncoder();
  let closed = false;
  let watching: (() => void)[] = [];
  const cleanups: (() => void)[] = [];

  const stop = () => {
    if (closed) return;
    closed = true;
    for (const cleanup of [...cleanups, ...watching]) cleanup();
  };

  const stream = new ReadableStream<Uint8Array>({
    start(controller) {
      const write = (chunk: string) => {
        if (closed) return;
        try {
          controller.enqueue(encoder.encode(chunk));
        } catch {
          stop();
        }
      };

      let timer: ReturnType<typeof setTimeout> | undefined;
      let sending = false;
      // With no monitor on a serverless host, this stream writes down what it sees change, for Activity.
      const seen = isServerless() && home.role !== "guest" ? new Map<string, Device>() : null;
      let queued = false;

      const send = async () => {
        if (sending) {
          queued = true;
          return;
        }
        sending = true;
        try {
          const snapshot = await loadHome(home.homeId);
          write(`event: snapshot\ndata: ${JSON.stringify(view(snapshot))}\n\n`);
          if (isServerless()) void recordSnapshot(home.homeId, snapshot.devices);
          if (seen) {
            if (seen.size) await logSeenChanges(home.homeId, seen, snapshot.devices, new Date()).catch(error => console.error(error));
            seen.clear();
            for (const device of snapshot.devices) seen.set(device.id, device);
          }
        } catch (error) {
          console.error(error);
        } finally {
          sending = false;
          if (queued) {
            queued = false;
            schedule();
          }
        }
      };

      const schedule = () => {
        if (timer || closed) return;
        timer = setTimeout(() => {
          timer = undefined;
          void send();
        }, THROTTLE_MS);
      };

      const watchIntegrations = async () => {
        for (const cleanup of watching) cleanup();
        const rows = await db.select().from(integration).where(eq(integration.userId, home.homeId));
        watching = rows.flatMap(row => {
          const stops: (() => void)[] = [listen(integrationTopic(row.id), schedule)];
          try {
            const unsubscribe = createProvider(row).subscribe?.(schedule);
            if (unsubscribe) stops.push(unsubscribe);
          } catch (error) {
            console.error(error);
          }
          return stops;
        });
        if (closed) for (const cleanup of watching) cleanup();
      };

      cleanups.push(listen(userTopic(home.homeId), () => void watchIntegrations().then(schedule)));
      cleanups.push(listen(activityTopic(home.homeId), () => write("event: activity\ndata: \n\n")));
      const heartbeat = setInterval(() => write("event: ping\ndata: \n\n"), HEARTBEAT_MS);
      cleanups.push(() => clearInterval(heartbeat), () => clearTimeout(timer));
      request.signal.addEventListener("abort", () => {
        stop();
        try {
          controller.close();
        } catch {}
      });

      if (isServerless()) {
        const lifetime = setTimeout(() => {
          stop();
          try {
            controller.close();
          } catch {}
        }, SERVERLESS_LIFETIME_MS);
        cleanups.push(() => clearTimeout(lifetime));
      }
      write("retry: 3000\n\n");
      void watchIntegrations().then(send);
    },
    cancel: stop,
  });

  return new Response(stream, {
    headers: {
      "Content-Type": "text/event-stream",
      "Cache-Control": "no-cache, no-transform",
      Connection: "keep-alive",
      "X-Accel-Buffering": "no",
    },
  });
}
