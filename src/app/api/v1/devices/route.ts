import { updateDevice } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Changes how Hearth shows a device, such as muting it in Activity: `{ id, change }`. */
export async function PATCH(request: Request) {
  const body = await readJson(request);
  return runAction(() => updateDevice(String(body?.id ?? ""), body?.change));
}
