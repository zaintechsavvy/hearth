import { cookies } from "next/headers";
import { NextResponse } from "next/server";
import { unseal } from "@/lib/crypto";
import { readableError } from "@/lib/home";
import { requestOrigin } from "@/lib/lan-origin";
import { NATIVE_RETURN, SIGN_IN_COOKIE, appOrigin } from "@/lib/spotify/auth";
import { completeSignIn } from "@/lib/spotify/client";
import { getHome } from "@/lib/session";

interface Pending { state: string; verifier: string; homeId: string; clientId: string; redirect: string; native?: boolean }

/**
 * Where Spotify sends the person back: trades the code for tokens, then returns to Settings saying how it went. A sign in
 * the native app started carries its home in the sealed cookie and goes back to the app, since its browser has no session.
 */
export async function GET(request: Request) {
  const params = new URL(request.url).searchParams;
  const jar = await cookies();
  const raw = jar.get(SIGN_IN_COOKIE)?.value;
  let pending: Pending | null = null;
  try {
    pending = raw ? unseal<Pending>(raw) : null;
  } catch {}
  const home = pending?.native ? null : await getHome();
  if (!pending?.native && !home) return NextResponse.redirect(new URL("/sign-in", request.url));
  const back = (outcome: string, reason?: string) => {
    const query = new URLSearchParams({ spotify: outcome, ...(reason ? { reason } : {}) });
    const response = NextResponse.redirect(pending?.native ? `${NATIVE_RETURN}?${query}` : new URL(`/settings?${query}#spotify`, appOrigin(requestOrigin(request))));
    response.cookies.delete({ name: SIGN_IN_COOKIE, path: "/api/spotify" });
    return response;
  };
  if (params.get("error")) return back(params.get("error") === "access_denied" ? "denied" : "failed", params.get("error") ?? undefined);
  const code = params.get("code");
  if (!pending || !code || pending.state !== params.get("state") || (home && (pending.homeId !== home.homeId || home.role !== "owner"))) return back("expired");
  try {
    await completeSignIn(pending.homeId, pending.clientId, code, pending.verifier, pending.redirect);
    return back("connected");
  } catch (error) {
    return back("failed", readableError(error));
  }
}
