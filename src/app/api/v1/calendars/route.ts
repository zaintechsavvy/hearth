import { addCalendar, removeCalendar } from "@/lib/actions";
import { readJson, runAction } from "@/lib/api-v1";

/** Adds a calendar from its secret iCal address: `{ name, url, color }`. */
export async function POST(request: Request) {
  const body = await readJson(request);
  return runAction(() => addCalendar(body));
}

/** Removes a calendar: `{ id }`. */
export async function DELETE(request: Request) {
  const body = await readJson(request);
  return runAction(() => removeCalendar(String(body?.id ?? "")));
}
