import { runAction } from "@/lib/api-v1";
import { leaveHome } from "@/lib/household-actions";

/** Leaves the home this person shares, back to their own. */
export async function POST() {
  return runAction(() => leaveHome());
}
