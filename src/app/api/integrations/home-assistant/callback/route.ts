import { revalidatePath } from "next/cache";
import { cookies } from "next/headers";
import { unseal } from "@/lib/crypto";
import { readableError } from "@/lib/home";
import { COOKIE_PATH, SIGN_IN_COOKIE, exchangeCode } from "@/lib/integrations/home-assistant-auth";
import { finish, saveHomeAssistant } from "@/lib/integrations/home-assistant-sign-in";
import { requestOrigin } from "@/lib/lan-origin";
import { getHome } from "@/lib/session";
import { appOrigin } from "@/lib/spotify/auth";

interface Pending { state: string; homeId: string; url: string; name: string; clientId: string; native: boolean; next: string | null }

/** Where Home Assistant sends the owner back: trades the code for a refresh token, checks it works, and saves the connection. */
export async function GET(request: Request) {
  const params = new URL(request.url).searchParams;
  const origin = appOrigin(requestOrigin(request));
  const jar = await cookies();
  let pending: Pending | null = null;
  try {
    const raw = jar.get(SIGN_IN_COOKIE)?.value;
    pending = raw ? unseal<Pending>(raw) : null;
  } catch {}
  jar.delete({ name: SIGN_IN_COOKIE, path: COOKIE_PATH });
  const native = Boolean(pending?.native);
  const code = params.get("code");
  if (!pending || !code || pending.state !== params.get("state")) return finish(native, origin, { error: "That sign in ran out or came back to another Hearth. Start again." });
  if (!native) {
    const home = await getHome();
    if (!home || home.homeId !== pending.homeId || home.role !== "owner") return finish(false, origin, { error: "Sign in to Hearth as its owner, then start again." });
  }
  try {
    const tokens = await exchangeCode(pending.url, code, pending.clientId);
    const id = await saveHomeAssistant(pending.homeId, pending.name, pending.url, tokens);
    revalidatePath("/", "layout");
    return finish(native, origin, { id, next: pending.next });
  } catch (error) {
    return finish(native, origin, { error: readableError(error) });
  }
}
