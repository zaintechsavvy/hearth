import { NextResponse } from "next/server";
import { apnsKeyConfig, sendApns } from "@/lib/apns";
import { RELAY_MAX_PAYLOAD, parseRelayRequest, rateLimiter } from "@/lib/apns-relay";

const perAddress = rateLimiter(300, 60_000);
const perToken = rateLimiter(30, 60_000);

/**
 * Sends a push for a self-hosted Hearth that has no Apple key: `{ token, environment, type, payload, collapseId? }`.
 * Only this deployment's own topics are used, and nothing about the payload is logged.
 */
export async function POST(request: Request) {
  const config = apnsKeyConfig();
  if (!config) return NextResponse.json({ reason: "RelayUnavailable" }, { status: 404 });
  const address = request.headers.get("x-forwarded-for")?.split(",")[0]?.trim() || "unknown";
  if (!perAddress(address)) return NextResponse.json({ reason: "TooManyRequests" }, { status: 429 });
  if (Number(request.headers.get("content-length") ?? 0) > RELAY_MAX_PAYLOAD * 2) return NextResponse.json({ reason: "PayloadTooLarge" }, { status: 413 });
  const parsed = parseRelayRequest(await request.text());
  if (!parsed.ok) return NextResponse.json({ reason: parsed.reason }, { status: parsed.status });
  if (!perToken(parsed.value.token)) return NextResponse.json({ reason: "TooManyRequests" }, { status: 429 });
  const result = await sendApns(config, parsed.value);
  return NextResponse.json({ reason: result.reason }, { status: result.status || 502 });
}
