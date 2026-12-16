import { afterEach, describe, expect, it, vi } from "vitest";
import { authorizeUrl, exchangeCode, homeAssistantToken } from "./home-assistant-auth";

afterEach(() => vi.unstubAllGlobals());

const answering = (body: object, status = 200) => {
  const fetched = vi.fn<(url: URL, init: RequestInit) => Promise<Response>>(async () => Response.json(body, { status }));
  vi.stubGlobal("fetch", fetched);
  return fetched;
};

describe("Home Assistant sign in", () => {
  it("sends people to Home Assistant's authorize page with Hearth's address as the client", () => {
    const url = new URL(authorizeUrl("http://ha.local:8123", { clientId: "https://hearth.test/", redirectUri: "https://hearth.test/api/integrations/home-assistant/callback", state: "s" }));
    expect(url.origin + url.pathname).toBe("http://ha.local:8123/auth/authorize");
    expect(Object.fromEntries(url.searchParams)).toEqual({ client_id: "https://hearth.test/", redirect_uri: "https://hearth.test/api/integrations/home-assistant/callback", state: "s" });
  });

  it("trades the code for tokens", async () => {
    const fetched = answering({ access_token: "a", expires_in: 1800, refresh_token: "r", token_type: "Bearer" });
    expect(await exchangeCode("http://ha.local:8123/", "c", "https://hearth.test/", 1000)).toEqual({ token: "a", refreshToken: "r", clientId: "https://hearth.test/", expiresAt: 1_801_000 });
    expect(String(fetched.mock.calls[0][0])).toBe("http://ha.local:8123/auth/token");
    expect(Object.fromEntries(fetched.mock.calls[0][1].body as URLSearchParams)).toEqual({ grant_type: "authorization_code", code: "c", client_id: "https://hearth.test/" });
  });

  it("uses a long-lived token as it is, and renews an expired access token once", async () => {
    expect(await homeAssistantToken({ url: "http://ha.local", token: "long" })()).toBe("long");
    const fetched = answering({ access_token: "renewed", expires_in: 1800 });
    const token = homeAssistantToken({ url: "http://ha.local", token: "old", refreshToken: "refresh-once", clientId: "https://hearth.test/", expiresAt: 0 });
    expect(await Promise.all([token(), token()])).toEqual(["renewed", "renewed"]);
    expect(await token()).toBe("renewed");
    expect(fetched).toHaveBeenCalledTimes(1);
    expect(Object.fromEntries(fetched.mock.calls[0][1].body as URLSearchParams)).toEqual({ grant_type: "refresh_token", refresh_token: "refresh-once", client_id: "https://hearth.test/" });
  });

  it("keeps a fresh access token without asking", async () => {
    const fetched = answering({});
    expect(await homeAssistantToken({ url: "http://ha.local", token: "fresh", refreshToken: "refresh-fresh", clientId: "c", expiresAt: Date.now() + 600_000 })()).toBe("fresh");
    expect(fetched).not.toHaveBeenCalled();
  });
});
