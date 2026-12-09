import { betterAuth } from "better-auth";
import { drizzleAdapter } from "better-auth/adapters/drizzle";
import { nextCookies } from "better-auth/next-js";
import { bearer } from "better-auth/plugins";
import { MIN_PASSWORD_LENGTH } from "@/lib/auth-policy";
import { db } from "@/lib/db";
import * as schema from "@/lib/db/schema";

const trustedOrigins = (process.env.TRUSTED_ORIGINS ?? "").split(",").map(origin => origin.trim()).filter(Boolean);

export const auth = betterAuth({
  database: drizzleAdapter(db, { provider: "pg", schema }),
  trustedOrigins,
  emailAndPassword: {
    enabled: true,
    minPasswordLength: MIN_PASSWORD_LENGTH,
    disableSignUp: process.env.DISABLE_SIGNUP === "true",
  },
  user: { deleteUser: { enabled: true } },
  session: { cookieCache: { enabled: true, maxAge: 60 * 5 } },
  // The native app sends its session as a bearer token; the browser keeps using the cookie.
  plugins: [bearer({ requireSignature: true }), nextCookies()],
});
