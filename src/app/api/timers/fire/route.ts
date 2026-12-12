import { fireHostedSwitch, firing, timerCallbackUrl } from "@/lib/device-timers";
import { qstashConfig, verifySignature } from "@/lib/qstash";

/** QStash calls this when a hosted device timer ends. Its signature stands in for a session; the body is one Hearth published. */
export async function POST(request: Request) {
  const config = qstashConfig();
  const url = timerCallbackUrl();
  const body = await request.text();
  if (!config || !url || !verifySignature(request.headers.get("upstash-signature"), body, url, config.signingKeys)) return new Response(null, { status: 401 });
  const parsed = firing.safeParse(JSON.parse(body));
  if (!parsed.success) return new Response(null, { status: 400 });
  return Response.json({ fired: await fireHostedSwitch(parsed.data) });
}
