import { saveAlerts } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Which alerts the home sends. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => saveAlerts(body));
}
