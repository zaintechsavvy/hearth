import { betterAuth } from "better-auth";
import { APIError } from "better-auth/api";
import { drizzleAdapter } from "better-auth/adapters/drizzle";
import { nextCookies } from "better-auth/next-js";
import { bearer } from "better-auth/plugins";
import { MIN_PASSWORD_LENGTH } from "@/lib/auth-policy";
import { db } from "@/lib/db";
import * as schema from "@/lib/db/schema";
import { connectSupervisor } from "@/lib/integrations/supervisor-connection";
import { checkSignUp, INVITE_ERRORS, joinHome } from "@/lib/invites";
import { lanOrigin, trustsLan } from "@/lib/lan-origin";

const inviteOf = (body: unknown) => {
  const value = (body as { invite?: unknown } | undefined)?.invite;
  return typeof value === "string" && value ? value : null;
};

const trustedOrigins = (process.env.TRUSTED_ORIGINS ?? "").split(",").map(origin => origin.trim()).filter(Boolean);

export const auth = betterAuth({
  database: drizzleAdapter(db, { provider: "pg", schema }),
  trustedOrigins: request => [...trustedOrigins, lanOrigin(request?.headers.get("origin"))],
  emailAndPassword: {
    enabled: true,
    minPasswordLength: MIN_PASSWORD_LENGTH,
    disableSignUp: process.env.DISABLE_SIGNUP === "true",
  },
  user: { deleteUser: { enabled: true } },
  // The first account owns the Hearth; after that an account needs a household invite, which it joins on creation.
  databaseHooks: {
    user: {
      create: {
        before: async (_, context) => {
          const decision = await checkSignUp(inviteOf(context?.body));
          if (!decision.ok) throw new APIError("FORBIDDEN", { message: INVITE_ERRORS[decision.problem], code: "SIGN_UP_INVITE_ONLY" });
        },
        after: async (created, context) => {
          const code = inviteOf(context?.body);
          if (code) await joinHome(created.id, code);
          else await connectSupervisor(created.id);
        },
      },
    },
  },
  // The add-on is opened at plain http LAN addresses, where browsers drop Secure cookies.
  ...(trustsLan() && { advanced: { useSecureCookies: false } }),
  session: { cookieCache: { enabled: true, maxAge: 60 * 5 } },
  // The native app sends its session as a bearer token; the browser keeps using the cookie.
  plugins: [bearer({ requireSignature: true }), nextCookies()],
});
