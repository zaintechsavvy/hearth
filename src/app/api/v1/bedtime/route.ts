import { saveBedtime } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** What Good night does, for the household. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => saveBedtime(body));
}
