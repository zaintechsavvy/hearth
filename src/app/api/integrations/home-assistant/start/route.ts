import { randomBytes } from "node:crypto";
import { NextResponse } from "next/server";
import { seal } from "@/lib/crypto";
import { COOKIE_PATH, SIGN_IN_COOKIE, authorizeUrl, clientIdFor, redirectUriFor } from "@/lib/integrations/home-assistant-auth";
import { finish, readTicket, signInInput } from "@/lib/integrations/home-assistant-sign-in";
import { requestOrigin } from "@/lib/lan-origin";
import { safeNext } from "@/lib/safe-next";
import { getHome } from "@/lib/session";
import { appOrigin } from "@/lib/spotify/auth";

/**
 * Sends the owner to Home Assistant to sign Hearth in: `?url=&name=&next=` from the browser, or `?ticket=&app=1` from the
 * native app, whose browser has no session. The state waits in a sealed cookie for Home Assistant to send them back.
 */
export async function GET(request: Request) {
  const params = new URL(request.url).searchParams;
  const origin = appOrigin(requestOrigin(request));
  const native = params.get("app") === "1";
  const ticket = readTicket(params.get("ticket"));
  const home = ticket ? null : await getHome();
  if (!ticket && !home) return native ? finish(true, origin, { error: "Sign in to Hearth again, then try once more." }) : NextResponse.redirect(new URL(`/sign-in?${new URLSearchParams({ next: "/settings#connections" })}`, origin));
  if (home && home.role !== "owner") return finish(native, origin, { error: `Only ${home.ownerName} can connect Home Assistant.` });
  const parsed = signInInput.safeParse(ticket ?? { url: params.get("url") ?? "", name: params.get("name") ?? undefined });
  if (!parsed.success) return finish(native, origin, { error: parsed.error.issues[0]?.message ?? "Enter Home Assistant's address." });
  const state = randomBytes(16).toString("base64url");
  const clientId = clientIdFor(origin);
  const response = NextResponse.redirect(authorizeUrl(parsed.data.url, { clientId, redirectUri: redirectUriFor(origin), state }));
  response.cookies.set(SIGN_IN_COOKIE, seal({ state, homeId: ticket?.homeId ?? home!.homeId, ...parsed.data, clientId, native, next: safeNext(params.get("next")) }), {
    httpOnly: true, sameSite: "lax", secure: origin.startsWith("https:"), path: COOKIE_PATH, maxAge: 600,
  });
  return response;
}
