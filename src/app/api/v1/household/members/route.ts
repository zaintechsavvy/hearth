import { readJson, runAction } from "@/lib/api-v1";
import { removeMember, setGuestPages } from "@/lib/household-actions";

/** Chooses the pages a guest sees: `{ id, pages }`. */
export async function PATCH(request: Request) {
  const body = await readJson(request);
  return runAction(() => setGuestPages(String(body?.id ?? ""), body?.pages));
}

/** Removes someone from the home: `{ id }`. */
export async function DELETE(request: Request) {
  const body = await readJson(request);
  return runAction(() => removeMember(String(body?.id ?? "")));
}
