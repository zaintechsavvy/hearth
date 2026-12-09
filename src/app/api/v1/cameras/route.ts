import { addCamera, removeCamera, saveStreamRelay } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Adds an RTSP camera: `{ name, url, username?, password?, integrationId? }`. */
export async function POST(request: Request) {
  const body = await readJson(request);
  return runAction(() => addCamera(body));
}

/** Saves the go2rtc relay address: `{ url }`. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => saveStreamRelay(String(body?.url ?? "")));
}

/** Removes a camera: `{ id }`. */
export async function DELETE(request: Request) {
  const body = await readJson(request);
  return runAction(() => removeCamera(String(body?.id ?? "")));
}
