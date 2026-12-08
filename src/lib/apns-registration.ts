import { z } from "zod";

/** What the native app sends to register for notifications: its APNs device token as hex, and where it was built. */
export const apnsRegistration = z.object({
  token: z.string().regex(/^[0-9a-f]{64,200}$/i).transform(token => token.toLowerCase()),
  environment: z.enum(["sandbox", "production"]),
  bundleId: z.string().regex(/^[A-Za-z0-9.-]{3,155}$/),
  label: z.string().trim().max(80).default("iPhone"),
});
