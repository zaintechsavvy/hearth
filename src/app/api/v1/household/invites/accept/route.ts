import { revalidatePath } from "next/cache";
import { NextResponse } from "next/server";
import { readJson } from "@/lib/api-v1";
import { joinHome, type InviteProblem } from "@/lib/invites";
import { getUser } from "@/lib/session";

const STATUS: Record<InviteProblem, number> = { invalid: 404, expired: 410, used: 410, own: 409, shared: 409, closed: 403 };

/** Accepts a household invite for the signed-in person: `{ token }`. Accepting one again, or one to the home they are in already, succeeds. */
export async function POST(request: Request) {
  const user = await getUser();
  if (!user) return NextResponse.json({ error: "Sign in to continue." }, { status: 401 });
  const token = (await readJson(request))?.token;
  if (typeof token !== "string" || !token) return NextResponse.json({ error: "Send the invite's token.", code: "invalid" }, { status: 400 });
  const result = await joinHome(user.id, token);
  if (!result.ok) return NextResponse.json({ error: result.error, code: result.problem }, { status: STATUS[result.problem] });
  if (result.joined) revalidatePath("/", "layout");
  return NextResponse.json({ ok: true, homeId: result.homeId, role: result.role, joined: result.joined });
}
