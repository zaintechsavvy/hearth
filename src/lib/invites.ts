import "server-only";
import { and, eq, gt, isNull } from "drizzle-orm";
import { db } from "@/lib/db";
import { invite, membership, serverSetting, user } from "@/lib/db/schema";
import { publish, userTopic } from "@/lib/live/bus";

type InviteRow = Pick<typeof invite.$inferSelect, "ownerId" | "role" | "expiresAt" | "usedBy">;
type Role = InviteRow["role"];

export type InviteProblem = "invalid" | "expired" | "used" | "own" | "shared" | "closed";

export const INVITE_ERRORS: Record<InviteProblem, string> = {
  invalid: "That invite is not valid. Check the link, or ask for a new one.",
  expired: "This invite has expired. Ask for a new one.",
  used: "This invite was already used. Ask for a new one.",
  own: "This is your own home.",
  shared: "People share your home, so you cannot join another one.",
  closed: "This Hearth is invite only. Ask its owner for an invite.",
};

export type InviteDecision = { kind: "join" } | { kind: "already" } | { kind: "refuse"; problem: InviteProblem };

interface Person {
  id: string;
  /** The home they have joined, if any. */
  ownerId: string | null;
  role: Role | null;
  /** Whether others share their own home. */
  hosting: boolean;
}

/** What accepting an invite does for this person. Accepting again, or an invite to the home they are in already, changes nothing. */
export function inviteDecision(row: InviteRow | undefined, person: Person, now = new Date()): InviteDecision {
  if (!row) return { kind: "refuse", problem: "invalid" };
  const member = person.ownerId === row.ownerId;
  if (row.usedBy) return row.usedBy === person.id && member ? { kind: "already" } : { kind: "refuse", problem: "used" };
  if (row.expiresAt <= now) return member ? { kind: "already" } : { kind: "refuse", problem: "expired" };
  if (row.ownerId === person.id) return { kind: "refuse", problem: "own" };
  if (member && person.role === row.role) return { kind: "already" };
  if (person.hosting) return { kind: "refuse", problem: "shared" };
  return { kind: "join" };
}

/** Whether a new account may be made: the first one always, later ones only with an invite that still works, unless sign up is left open. */
export function signUpDecision(input: { hasUsers: boolean; open: boolean; code: string | null; row: InviteRow | undefined; now?: Date }): { ok: true } | { ok: false; problem: InviteProblem } {
  if (!input.hasUsers || input.open) return { ok: true };
  if (!input.code) return { ok: false, problem: "closed" };
  const decision = inviteDecision(input.row, { id: "", ownerId: null, role: null, hosting: false }, input.now);
  return decision.kind === "join" ? { ok: true } : { ok: false, problem: decision.kind === "refuse" ? decision.problem : "used" };
}

/** `HEARTH_OPEN_SIGNUP` decides when set; otherwise installs that already had separate homes when sign up was locked stay open. */
export const openSignUp = (stored: boolean, env: Record<string, string | undefined> = process.env) =>
  env.HEARTH_OPEN_SIGNUP === "true" || (env.HEARTH_OPEN_SIGNUP !== "false" && stored);

const storedOpen = async () => (await db.query.serverSetting.findFirst({ where: eq(serverSetting.key, "open_signup") }))?.value === true;

const findInvite = (code: string) => code.length > 0 && code.length <= 64 ? db.query.invite.findFirst({ where: eq(invite.code, code) }) : Promise.resolve(undefined);

const hasUsers = async () => (await db.select({ id: user.id }).from(user).limit(1)).length > 0;

/** Whether the sign up page can make an account with no invite. */
export async function signUpOpen() {
  return openSignUp(await storedOpen()) || !(await hasUsers());
}

export async function checkSignUp(code: string | null) {
  const [users, stored, row] = await Promise.all([hasUsers(), storedOpen(), code ? findInvite(code) : undefined]);
  return signUpDecision({ hasUsers: users, open: openSignUp(stored), code, row });
}

export type JoinResult = { ok: true; homeId: string; role: Role; joined: boolean } | { ok: false; problem: InviteProblem; error: string };

const refuse = (problem: InviteProblem): JoinResult => ({ ok: false, problem, error: INVITE_ERRORS[problem] });

/** Joins the home an invite belongs to and uses it up. The person's own home waits for them if they leave. */
export async function joinHome(userId: string, code: string): Promise<JoinResult> {
  const [row, current, hosted] = await Promise.all([
    findInvite(code),
    db.query.membership.findFirst({ where: eq(membership.memberId, userId) }),
    db.select({ id: membership.memberId }).from(membership).where(eq(membership.ownerId, userId)).limit(1),
  ]);
  const decision = inviteDecision(row, { id: userId, ownerId: current?.ownerId ?? null, role: current?.role ?? null, hosting: hosted.length > 0 });
  if (decision.kind === "refuse") return refuse(decision.problem);
  if (decision.kind === "already") return { ok: true, homeId: current!.ownerId, role: current!.role, joined: false };
  const claimed = await db.update(invite).set({ usedBy: userId })
    .where(and(eq(invite.code, code), isNull(invite.usedBy), gt(invite.expiresAt, new Date())))
    .returning({ ownerId: invite.ownerId, role: invite.role, pages: invite.pages });
  const won = claimed[0];
  if (!won) return refuse("used");
  await db.insert(membership).values({ memberId: userId, ownerId: won.ownerId, role: won.role, pages: won.pages })
    .onConflictDoUpdate({ target: membership.memberId, set: { ownerId: won.ownerId, role: won.role, pages: won.pages } });
  publish(userTopic(won.ownerId));
  return { ok: true, homeId: won.ownerId, role: won.role, joined: true };
}
