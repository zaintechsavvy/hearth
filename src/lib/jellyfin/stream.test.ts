import { beforeAll, describe, expect, it } from "vitest";
import { STREAM_TTL_MS, streamUrl, validStream } from "./stream";

beforeAll(() => { process.env.BETTER_AUTH_SECRET ??= "a test secret that is long enough to sign with"; });

const NOW = 1_800_000_000_000;
const ITEM = "f00dfeed00000000000000000000beef";

describe("streamUrl", () => {
  it("signs a link to Hearth's stream route that only that song and connection accept, until it expires", () => {
    const url = new URL(streamUrl("http://192.168.1.10:3000", "jf", ITEM, NOW));
    expect(url.origin + url.pathname).toBe(`http://192.168.1.10:3000/api/music/jellyfin/jf/stream/${ITEM}`);
    expect(url.searchParams.has("api_key")).toBe(false);
    expect(validStream("jf", ITEM, url.searchParams, NOW + 1000)).toBe(true);
    expect(validStream("jf", "0".repeat(32), url.searchParams, NOW)).toBe(false);
    expect(validStream("other", ITEM, url.searchParams, NOW)).toBe(false);
    expect(validStream("jf", ITEM, url.searchParams, NOW + STREAM_TTL_MS + 1)).toBe(false);
  });

  it("refuses a changed expiry or signature", () => {
    const params = new URL(streamUrl("https://hearth.example", "jf", ITEM, NOW)).searchParams;
    expect(validStream("jf", ITEM, new URLSearchParams({ expires: String(NOW + STREAM_TTL_MS - 1), signature: params.get("signature") ?? "" }), NOW)).toBe(false);
    expect(validStream("jf", ITEM, new URLSearchParams({ expires: params.get("expires") ?? "", signature: "nope" }), NOW)).toBe(false);
  });

  it("will not hand a speaker a localhost address", () => {
    expect(() => streamUrl("http://localhost:3000", "jf", ITEM, NOW)).toThrow(/BETTER_AUTH_URL/);
    expect(() => streamUrl("http://127.0.0.1:3000", "jf", ITEM, NOW)).toThrow(/BETTER_AUTH_URL/);
  });
});
