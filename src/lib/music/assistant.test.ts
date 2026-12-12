import { describe, expect, it } from "vitest";
import { assistantLibrary, assistantSearch } from "./assistant";

/** Trimmed from the answers of Music Assistant's `get_library` and `search` actions, with a Jellyfin and a Tidal provider. */
const LIBRARY = {
  items: [
    { media_type: "album", uri: "library://album/12", name: "In Rainbows", version: "", image: "https://resources.tidal.com/images/abc/640x640.jpg", favorite: true, artists: [{ media_type: "artist", uri: "library://artist/3", name: "Radiohead" }] },
    { media_type: "album", uri: "library://album/13", name: "Kid A", version: "Remastered", image: "http://192.168.1.5:8097/imageproxy?path=x", artists: [{ name: "Radiohead" }] },
    { media_type: "album", name: "No uri" },
  ],
  limit: 200, offset: 0, order_by: "name", media_type: "album",
};
const SEARCH = {
  artists: [{ media_type: "artist", uri: "library://artist/3", name: "Radiohead", image: null }],
  albums: [],
  tracks: [{ media_type: "track", uri: "jellyfin--Xy7://track/f00d", name: "Reckoner", image: null, artists: [{ name: "Radiohead" }], album: { name: "In Rainbows" } }],
  playlists: [{ media_type: "playlist", uri: "library://playlist/4", name: "Rainy day" }],
  radio: [{ media_type: "radio", uri: "tunein--1://radio/s1", name: "Radio Paradise" }],
};

describe("assistantLibrary", () => {
  it("maps library items, keeping only covers on the open web", () => {
    expect(assistantLibrary(LIBRARY)).toEqual([
      { title: "In Rainbows", subtitle: "Radiohead", kind: "album", media: { id: "library://album/12", type: "album" }, artwork: "https://resources.tidal.com/images/abc/640x640.jpg", playable: true, expandable: true },
      { title: "Kid A (Remastered)", subtitle: "Radiohead", kind: "album", media: { id: "library://album/13", type: "album" }, artwork: null, playable: true, expandable: true },
    ]);
    expect(assistantLibrary(null)).toEqual([]);
  });
});

describe("assistantSearch", () => {
  it("sorts results by kind, with radio stations among the songs", () => {
    const found = assistantSearch(SEARCH);
    expect(found.artist?.map(item => item.title)).toEqual(["Radiohead"]);
    expect(found.track?.map(item => [item.title, item.subtitle, item.media.type, item.expandable])).toEqual([["Reckoner", "Radiohead", "track", false], ["Radio Paradise", null, "radio", false]]);
    expect(found.album).toEqual([]);
    expect(found.playlist?.map(item => item.media.id)).toEqual(["library://playlist/4"]);
  });
});
