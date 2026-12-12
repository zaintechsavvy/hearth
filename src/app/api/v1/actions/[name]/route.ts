import { NextResponse } from "next/server";
import { z } from "zod";
import {
  addReminder, createScene, deleteAutomation, deleteScene, removeReminder, runAutomation, saveAutomation, saveLayout, setAutomationEnabled, setReminderDone,
  snoozeAutomation, updateScene,
} from "@/lib/actions";
import { switchLater } from "@/lib/device-timers";
import { clearNotes, controlTimer, deleteWidgetItem, saveWidgetItem, setDoseTaken, setPackageStatus, waterPlant } from "@/lib/widget-actions";
import { getHome } from "@/lib/session";

/** The server actions the native app may call, by name; each checks its own input and the caller's role. */
const ACTIONS: Record<string, (...args: never[]) => Promise<{ ok: true; id?: string } | { ok: false; error: string }>> = {
  saveWidgetItem, deleteWidgetItem, setDoseTaken, waterPlant, setPackageStatus, controlTimer, clearNotes,
  addReminder, setReminderDone, removeReminder,
  saveAutomation, setAutomationEnabled, snoozeAutomation, deleteAutomation, runAutomation,
  createScene, updateScene, deleteScene, saveLayout, switchLater,
};

const body = z.object({ args: z.array(z.unknown()).max(4) });

export async function POST(request: Request, { params }: RouteContext<"/api/v1/actions/[name]">) {
  if (!(await getHome())) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  const action = Object.hasOwn(ACTIONS, (await params).name) ? ACTIONS[(await params).name] : undefined;
  if (!action) return NextResponse.json({ error: "That action is not known." }, { status: 404 });
  const parsed = body.safeParse(await request.json().catch(() => null));
  if (!parsed.success) return NextResponse.json({ error: "Send the action's arguments as args." }, { status: 400 });
  const result = await action(...(parsed.data.args as never[]));
  return result.ok ? NextResponse.json(result) : NextResponse.json({ error: result.error }, { status: 400 });
}
