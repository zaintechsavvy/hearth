import "server-only";
import { randomBytes } from "node:crypto";
import { seal, unsealOrNull } from "@/lib/crypto";
import { IntegrationError } from "@/lib/integrations/types";
import { APP_REDIRECT_URI, APP_SIGN_IN_MS, authorizeUrl, pkcePair } from "./auth";
import { clientIdOf, completeSignIn, spotifyLinkOf } from "./client";

interface Ticket { state: string; verifier: string; homeId: string; clientId: string; expires: number }

const ranOut = () => new IntegrationError("That sign-in ran out. Connect again.");

/**
 * Starts the native app's sign in. Spotify sends the app straight back to `APP_REDIRECT_URI`, which works for a Hearth
 * on plain http where Spotify accepts no redirect, and the PKCE verifier rides along sealed in a ticket the app hands back.
 */
export async function startAppSignIn(homeId: string) {
  const clientId = clientIdOf(await spotifyLinkOf(homeId));
  if (!clientId) throw new IntegrationError("Paste your Spotify app's Client ID first.");
  const { verifier, challenge } = pkcePair();
  const state = randomBytes(16).toString("base64url");
  const ticket = seal({ state, verifier, homeId, clientId, expires: Date.now() + APP_SIGN_IN_MS } satisfies Ticket);
  return { url: authorizeUrl({ clientId, redirectUri: APP_REDIRECT_URI, challenge, state }), ticket };
}

/** Trades the code Spotify gave the app for tokens, once the ticket shows this home started that sign in moments ago with the Client ID it still has. */
export async function finishAppSignIn(homeId: string, { code, state, ticket }: { code: unknown; state: unknown; ticket: unknown }) {
  const pending = typeof ticket === "string" ? unsealOrNull<Ticket>(ticket) : null;
  if (!pending || typeof code !== "string" || !code || pending.state !== state || pending.homeId !== homeId || pending.expires < Date.now()) throw ranOut();
  if (clientIdOf(await spotifyLinkOf(homeId)) !== pending.clientId) throw ranOut();
  await completeSignIn(homeId, pending.clientId, code, pending.verifier, APP_REDIRECT_URI);
}
