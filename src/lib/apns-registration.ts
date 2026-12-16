import { z } from "zod";

const hexToken = (longest: number) => z.string().regex(new RegExp(`^[0-9a-f]{64,${longest}}$`, "i")).transform(token => token.toLowerCase());

/** What the native app sends to register for notifications: its APNs device token as hex, and where it was built. */
export const apnsRegistration = z.object({
  token: hexToken(200),
  environment: z.enum(["sandbox", "production"]),
  bundleId: z.string().regex(/^[A-Za-z0-9.-]{3,155}$/),
  label: z.string().trim().max(80).default("iPhone"),
});

/** A Live Activity's push token, the Hearth device it follows, and what it shows now, in `HearthActivity.ContentState`'s shape. */
export const liveActivityRegistration = z.object({
  activityId: z.string().min(1).max(200),
  token: hexToken(400),
  kind: z.enum(["garage", "fanTimer", "doorbell", "timer"]),
  deviceId: z.string().min(1).max(300),
  environment: z.enum(["sandbox", "production"]),
  shown: z.object({
    state: z.string().max(80),
    since: z.iso.datetime({ offset: true }),
    endsAt: z.iso.datetime({ offset: true }).optional(),
    moving: z.boolean(),
  }).optional(),
});
