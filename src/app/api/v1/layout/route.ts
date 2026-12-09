import { saveLayout } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Saves one page's tiles: `{ pageId, tiles }`, validated by the same schema as the web editor. */
export async function PUT(request: Request) {
  const body = await readJson(request);
  return runAction(() => saveLayout(body?.tiles, typeof body?.pageId === "string" ? body.pageId : undefined));
}
