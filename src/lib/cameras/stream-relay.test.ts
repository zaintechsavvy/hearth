import { afterEach, describe, expect, it, vi } from "vitest";
import { relayStreamName, rtspSource, StreamRelay } from "./stream-relay";

describe("rtspSource", () => {
  it("percent encodes credentials into the URL", () => {
    expect(rtspSource({ url: "rtsp://10.0.0.5:554/live", username: "admin", password: "p@ss:w/rd" })).toBe("rtsp://admin:p%40ss%3Aw%2Frd@10.0.0.5:554/live");
  });

  it("leaves URLs without credentials alone", () => {
    expect(rtspSource({ url: "rtsp://10.0.0.5/stream" })).toBe("rtsp://10.0.0.5/stream");
    expect(relayStreamName("a-b-c")).toBe("hearth_abc");
  });
});

describe("StreamRelay HLS", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("asks go2rtc for fMP4 HLS that keeps camera sound, and its parts under api/hls", async () => {
    const fetch = vi.fn<typeof globalThis.fetch>(async () => new Response(""));
    vi.stubGlobal("fetch", fetch);
    const relay = new StreamRelay("http://relay.local:1984");
    await relay.hls("hearth_abc");
    await relay.hlsPart("segment.m4s", new URLSearchParams({ id: "x1", n: "4" }));
    expect(fetch.mock.calls.map(([url]) => String(url))).toEqual([
      "http://relay.local:1984/api/stream.m3u8?src=hearth_abc&mp4=flac",
      "http://relay.local:1984/api/hls/segment.m4s?id=x1&n=4",
    ]);
  });
});
