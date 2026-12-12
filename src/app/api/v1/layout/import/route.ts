import { importLayout } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Imports a layout export: `{ file, mode }`, where `mode` is `replace` or `add`. */
export async function POST(request: Request) {
  const body = await readJson(request);
  return runAction(() => importLayout(body?.file, body?.mode));
}
