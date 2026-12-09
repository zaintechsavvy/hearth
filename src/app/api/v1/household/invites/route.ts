import { readJson, runAction } from "@/lib/api-v1";
import { createInvite, revokeInvite } from "@/lib/household-actions";

/** Makes a one-time invite: `{ role, pages? }`, answering with its `code`. */
export async function POST(request: Request) {
  const body = await readJson(request);
  return runAction(() => createInvite(body));
}

/** Revokes an invite: `{ code }`. */
export async function DELETE(request: Request) {
  const body = await readJson(request);
  return runAction(() => revokeInvite(String(body?.code ?? "")));
}
