import { addIntegration, removeIntegration } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Connects Home Assistant, a Matter server, Frigate, Jellyfin, or the demo home after checking it answers: `{ kind, name, url?, token?, apiKey?, username?, password? }`. */
export async function POST(request: Request) {
  const body = await readJson(request);
  return runAction(() => addIntegration(body));
}

/** Removes a connection and its tiles: `{ id }`. */
export async function DELETE(request: Request) {
  const body = await readJson(request);
  return runAction(() => removeIntegration(String(body?.id ?? "")));
}
