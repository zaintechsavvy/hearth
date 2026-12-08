import "server-only";
import { NextResponse } from "next/server";
import type { ActionResult } from "@/lib/action-helpers";
import { getHome } from "@/lib/session";

/**
 * Runs a server action for a client that cannot call one, such as the native app, and answers with its result.
 * Actions check the session themselves; this checks it first only so a signed-out request gets a 401.
 */
export async function runAction(action: () => Promise<ActionResult>) {
  if (!(await getHome())) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  const result = await action();
  return result.ok ? NextResponse.json(result) : NextResponse.json({ error: result.error }, { status: 400 });
}

export const readJson = (request: Request) => request.json().catch(() => null) as Promise<Record<string, unknown> | null>;
