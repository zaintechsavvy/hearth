import { getSessionCookie } from "better-auth/cookies";
import { NextResponse, type NextRequest } from "next/server";
import { siteOnly } from "@/lib/light-mode";
import { setupProblems } from "@/lib/setup-check";

const SITE = ["/", "/demo", "/how-it-works", "/guide", "/install", "/integrations", "/privacy", "/support"];
/** The one API a site-only Hearth still serves: the push relay, for self-hosted servers without Apple's key. */
const RELAY = "/api/v1/relay/apns";
const PUBLIC = [...SITE, "/sign-in", "/sign-up"];
const SETUP = "/setup";

export function proxy(request: NextRequest) {
  const { pathname, search } = request.nextUrl;
  const api = pathname.startsWith("/api/");
  if (siteOnly()) {
    if (SITE.includes(pathname) || pathname.startsWith("/integrations/") || pathname === RELAY) return NextResponse.next();
    return api ? NextResponse.json({ error: "This Hearth is only the public site." }, { status: 404 }) : NextResponse.redirect(new URL("/install", request.url));
  }
  if (pathname !== SETUP && setupProblems().length) {
    return api ? NextResponse.json({ error: "Hearth is not set up yet. Open /setup to see what is missing." }, { status: 503 }) : NextResponse.rewrite(new URL(SETUP, request.url));
  }
  if (api || pathname === SETUP || PUBLIC.includes(pathname) || pathname.startsWith("/integrations/") || getSessionCookie(request)) return NextResponse.next();
  const target = new URL("/sign-in", request.url);
  if (pathname !== "/dashboard") target.searchParams.set("next", `${pathname}${search}`);
  return NextResponse.redirect(target);
}

export const config = { matcher: ["/((?!_next|favicon.ico|.*\\.[a-z0-9]+$).*)"] };
