import { addRoom, removeRoom, renameRoom, reorderRooms } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Adds a room: `{ name }`. */
export async function POST(request: Request) {
  const body = await readJson(request);
  return runAction(() => addRoom(body?.name));
}

/** Renames a room everywhere it shows: `{ from, to }`. */
export async function PATCH(request: Request) {
  const body = await readJson(request);
  return runAction(() => renameRoom(String(body?.from ?? ""), body?.to));
}

/** Puts the rooms in this order: `{ order }`. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => reorderRooms(body?.order));
}

/** Removes a room; its devices move to no room: `{ name }`. */
export async function DELETE(request: Request) {
  const body = await readJson(request);
  return runAction(() => removeRoom(String(body?.name ?? "")));
}
