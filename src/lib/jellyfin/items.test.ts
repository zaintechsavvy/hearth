import { describe, expect, it } from "vitest";
import { jellyfinItems, jellyfinRoot, jellyfinSearch, libraryUser, shuffled, type JellyfinItem } from "./items";

/** Trimmed from Jellyfin 10.10's `/Items` answers for a music library. */
const album: JellyfinItem = { Id: "a1b2c3d4e5f60718293a4b5c6d7e8f90", Name: "In Rainbows", Type: "MusicAlbum", AlbumArtist: "Radiohead", Artists: ["Radiohead"], ImageTags: { Primary: "8c1f0e2d9a" }, ProductionYear: 2007 };
const track: JellyfinItem = {
  Id: "f00dfeed00000000000000000000beef", Name: "Weird Fishes/Arpeggi", Type: "Audio", AlbumArtist: "Radiohead", Artists: ["Radiohead"],
  AlbumId: album.Id, AlbumPrimaryImageTag: "8c1f0e2d9a", ImageTags: {}, RunTimeTicks: 3_181_200_000,
};
const artist: JellyfinItem = { Id: "0123456789abcdef0123456789abcdef", Name: "Radiohead", Type: "MusicArtist", ImageTags: {} };
const playlist: JellyfinItem = { Id: "abcdefabcdefabcdefabcdefabcdefab", Name: "Sunday morning", Type: "Playlist", MediaType: "Audio", ImageTags: { Primary: "77aa" } };
const videos: JellyfinItem = { Id: "99999999999999999999999999999999", Name: "Concerts", Type: "Playlist", MediaType: "Video" };
const book: JellyfinItem = { Id: "88888888888888888888888888888888", Name: "A book", Type: "AudioBook" };

describe("jellyfinItems", () => {
  it("maps albums, songs, artists, and playlists with covers through Hearth", () => {
    expect(jellyfinItems("jf", [album, track, artist, playlist])).toEqual([
      { title: "In Rainbows", subtitle: "Radiohead", kind: "album", media: { id: album.Id, type: "album" }, artwork: `/api/music/jellyfin/jf/image/${album.Id}?tag=8c1f0e2d9a`, playable: true, expandable: true },
      { title: "Weird Fishes/Arpeggi", subtitle: "Radiohead", kind: "track", media: { id: track.Id, type: "track" }, artwork: `/api/music/jellyfin/jf/image/${album.Id}?tag=8c1f0e2d9a`, playable: true, expandable: false, duration: 318 },
      { title: "Radiohead", subtitle: null, kind: "artist", media: { id: artist.Id, type: "artist" }, artwork: null, playable: true, expandable: true },
      { title: "Sunday morning", subtitle: null, kind: "playlist", media: { id: playlist.Id, type: "playlist" }, artwork: `/api/music/jellyfin/jf/image/${playlist.Id}?tag=77aa`, playable: true, expandable: true },
    ]);
  });

  it("leaves out video playlists and items that are not music", () => {
    expect(jellyfinItems("jf", [videos, book, { Id: "x", Type: "Audio" }])).toEqual([]);
    expect(jellyfinItems("jf", undefined)).toEqual([]);
  });
});

describe("jellyfinRoot", () => {
  it("lists the Albums and Artists folders before the playlists", () => {
    const root = jellyfinRoot("jf", [playlist, videos]);
    expect(root.items.map(item => [item.title, item.kind, item.media.id])).toEqual([["Albums", "other", "hearth:albums"], ["Artists", "other", "hearth:artists"], ["Sunday morning", "playlist", playlist.Id]]);
  });
});

describe("jellyfinSearch", () => {
  it("puts the artist named exactly as searched on top", () => {
    const result = jellyfinSearch("radiohead", "jf", { track: [track], album: [album], artist: [artist], playlist: [] });
    expect(result.top?.media.id).toBe(artist.Id);
    expect(result.sections.track?.map(item => item.title)).toEqual(["Weird Fishes/Arpeggi"]);
    expect(result.next).toEqual({});
  });
});

describe("libraryUser", () => {
  it("reads the library as the first enabled administrator, or the first user", () => {
    expect(libraryUser([{ Id: "1", Policy: { IsAdministrator: true, IsDisabled: true } }, { Id: "2" }, { Id: "3", Policy: { IsAdministrator: true } }])?.Id).toBe("3");
    expect(libraryUser([{ Id: "2", Policy: {} }])?.Id).toBe("2");
    expect(libraryUser([])).toBeNull();
  });
});

describe("shuffled", () => {
  it("keeps every item once", () => {
    const random = [0.1, 0.9, 0.5][Symbol.iterator]();
    expect(shuffled([1, 2, 3, 4], () => random.next().value ?? 0).sort()).toEqual([1, 2, 3, 4]);
  });
});
