import { setOpenMethod } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** How opening the home is confirmed: `{ method, pin? }`. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => setOpenMethod(body?.method, typeof body?.pin === "string" ? body.pin : undefined));
}
