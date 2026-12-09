import { addPage, deletePage, movePage, renamePage } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Adds a dashboard page: `{ name }`, answering with its `id`. */
export async function POST(request: Request) {
  const body = await readJson(request);
  return runAction(() => addPage(body?.name));
}

/** Renames a page: `{ id, name }`. */
export async function PATCH(request: Request) {
  const body = await readJson(request);
  return runAction(() => renamePage(String(body?.id ?? ""), body?.name));
}

/** Moves a page one place: `{ id, by }`, where `by` is -1 or 1. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => movePage(String(body?.id ?? ""), Number(body?.by ?? 0)));
}

/** Deletes a page: `{ id }`. */
export async function DELETE(request: Request) {
  const body = await readJson(request);
  return runAction(() => deletePage(String(body?.id ?? "")));
}
