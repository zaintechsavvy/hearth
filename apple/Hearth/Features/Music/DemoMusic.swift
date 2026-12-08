import Foundation

/// The demo home's music: two speakers, a small library drawn with the web demo's covers, and playback that runs on the device.
enum DemoMusic {
    struct Track: Sendable {
        var id: String
        var title: String
        var artist: String
        var album: String
        var duration: Double
        var artwork: String
    }

    private struct Collection: Sendable {
        var id: String
        var title: String
        var subtitle: String?
        var kind: String
        var artwork: String?
        var tracks: [Track]
    }

    private static let records: [(title: String, artist: String, songs: [(String, Double)])] = [
        ("Slow Tide", "Harbor Lights", [("Slow Tide", 222), ("Lanterns", 201), ("Low Water", 238), ("Salt Air", 189), ("Harbour Wall", 254)]),
        ("Paper Planes in June", "Margo Vale", [("Paper Planes in June", 245), ("Kite String", 198), ("Sunroom", 212), ("Open Window", 231)]),
        ("Night Bus", "The Quiet Hours", [("Night Bus", 198), ("Last Stop", 224), ("Sodium Light", 207), ("Rain on Glass", 243)]),
        ("Fieldnotes", "Ada Rowe", [("Fieldnotes", 176), ("Hedgerow", 204), ("Morning Frost", 191), ("Pressed Flowers", 219)]),
    ]

    private static let albums: [Collection] = records.enumerated().map { index, record in
        let art = "/demo/covers/\(index + 1).svg"
        return Collection(id: "demo:album:\(index)", title: record.title, subtitle: record.artist, kind: "album", artwork: art, tracks: record.songs.enumerated().map { number, song in
            Track(id: "demo:track:\(index):\(number)", title: song.0, artist: record.artist, album: record.title, duration: song.1, artwork: art)
        })
    }

    private static func pick(_ picks: [(Int, Int)]) -> [Track] { picks.map { albums[$0.0].tracks[$0.1] } }

    private static let playlists: [Collection] = [
        Collection(id: "demo:playlist:liked", title: "Liked songs", kind: "playlist", tracks: pick([(2, 0), (0, 1), (3, 2), (1, 0), (2, 3)])),
        Collection(id: "demo:playlist:0", title: "Sunday morning", subtitle: "Alex", kind: "playlist", artwork: "/demo/covers/2.svg", tracks: pick([(1, 2), (3, 0), (0, 3), (1, 3), (3, 3)])),
        Collection(id: "demo:playlist:1", title: "Late drives", subtitle: "Sam", kind: "playlist", artwork: "/demo/covers/3.svg", tracks: pick([(2, 1), (0, 0), (2, 2), (0, 4)])),
        Collection(id: "demo:playlist:2", title: "Focus", subtitle: "Alex", kind: "playlist", artwork: "/demo/covers/4.svg", tracks: pick([(3, 1), (0, 2), (3, 2), (1, 1)])),
    ]

    private static var collections: [Collection] { albums + playlists }

    private static func item(_ collection: Collection) -> MediaItem {
        MediaItem(title: collection.title, subtitle: collection.subtitle, kind: collection.kind, media: MediaRef(id: collection.id, type: collection.kind), artwork: collection.artwork, playable: true, expandable: true)
    }

    private static func item(_ track: Track, in context: String) -> MediaItem {
        MediaItem(title: track.title, subtitle: track.artist, kind: "track", media: MediaRef(id: track.id, type: context), artwork: track.artwork, playable: true, expandable: false, duration: track.duration)
    }

    private static func tracks(in context: String) -> [Track]? { collections.first { $0.id == context }?.tracks }

    private static func album(of trackId: String) -> String? { albums.first { $0.tracks.contains { $0.id == trackId } }?.id }

    // MARK: Home

    private static let can: MediaAbilities = {
        var can = MediaAbilities()
        can.pause = true; can.seek = true; can.next = true; can.previous = true; can.volume = true; can.shuffle = true
        can.repeat = true; can.group = true; can.play = true; can.queue = true
        return can
    }()

    static func devices(integration: String) -> [Device] {
        let first = albums[0].tracks[0]
        var withOutputs = can
        withOutputs.output = true
        return [
            .mediaPlayer(Entity(base: DeviceBase(id: "\(integration):music", integrationId: integration, name: "Music", room: "Living room", available: true), state: MediaPlayer(
                state: "playing", title: first.title, artist: first.artist, album: first.album, artwork: first.artwork, position: 52, positionAt: ISO8601.string(Date()), duration: first.duration,
                volume: 35, outputs: ["Living room speaker", "AirPods Pro", "Bose SoundLink Flex"], output: "Living room speaker", shuffle: false, repeat: .off, group: [],
                media: MediaRef(id: first.id, type: albums[0].id), can: withOutputs))),
            .mediaPlayer(Entity(base: DeviceBase(id: "\(integration):kitchen-speaker", integrationId: integration, name: "Kitchen speaker", room: "Kitchen", available: true), state: MediaPlayer(
                state: "idle", volume: 50, outputs: [], shuffle: false, repeat: .off, group: [], can: can))),
        ]
    }

    private static func tile(_ id: String, _ device: String, _ size: TileSize, _ cell: (Int, Int), _ variant: String? = nil) -> SavedTile {
        SavedTile(id: "tile-\(id)", kind: "media_player", link: "demo:\(device)", size: size, options: variant.map { ["variant": .string($0)] }, at: ["8": Cell(column: cell.0, row: cell.1)])
    }

    static let homeTiles = [
        tile("music-bar", "music", TileSize(4, 1), (0, 5)),
        tile("music-recent", "music", TileSize(4, 1), (4, 5), "recent"),
    ]

    static let page = DashboardPage(id: "music", name: "Music", layout: [
        tile("player", "music", TileSize(4, 2), (0, 0)),
        tile("upnext", "music", TileSize(4, 2), (4, 0), "upnext"),
        tile("album", "music", TileSize(2, 2), (0, 2)),
        tile("bar", "music", TileSize(4, 1), (2, 2)),
        tile("recent", "music", TileSize(4, 1), (2, 3), "recent"),
        tile("kitchen", "kitchen-speaker", TileSize(2, 2), (6, 2)),
    ])

    private static func load(_ player: inout Player, _ track: Track, context: String) {
        player.title = track.title
        player.artist = track.artist
        player.album = track.album
        player.artwork = track.artwork
        player.duration = track.duration
        player.position = 0
        player.positionAt = ISO8601.string(Date())
        player.media = MediaRef(id: track.id, type: context)
        player.state = "playing"
    }

    /// Skips and starts music, which the server's own prediction leaves to the player.
    static func apply(_ command: DeviceCommand, to device: Device) -> Device? {
        guard case .mediaPlayer(var player) = device, case .media(let media) = command else { return nil }
        switch media {
        case .next, .previous:
            guard let current = player.media, let list = tracks(in: current.type), let index = list.firstIndex(where: { $0.id == current.id }) else { return nil }
            if media == .previous, (player.livePosition() ?? 0) > 3 {
                player.position = 0
                player.positionAt = ISO8601.string(Date())
                return .mediaPlayer(player)
            }
            let step = player.shuffle == true && media == .next ? Int.random(in: 1..<max(2, list.count)) : media == .next ? 1 : -1
            load(&player, list[(index + step + list.count) % list.count], context: current.type)
        case .playMedia(let id, let type, _):
            if let list = tracks(in: id), let first = player.shuffle == true ? list.randomElement() : list.first {
                load(&player, first, context: id)
            } else if let context = tracks(in: type) != nil ? Optional(type) : album(of: id), let track = tracks(in: context)?.first(where: { $0.id == id }) {
                load(&player, track, context: context)
            } else {
                return nil
            }
        default: return nil
        }
        return .mediaPlayer(player)
    }

    // MARK: Library

    static var recent: RecentPlays {
        RecentPlays(items: [albums[2], playlists[1], albums[0], playlists[2], albums[3], albums[1]].map(item), tracks: [
            item(albums[2].tracks[0], in: albums[2].id), item(albums[0].tracks[1], in: albums[0].id), item(albums[3].tracks[2], in: albums[3].id),
        ])
    }

    static func browse(_ media: MediaRef?) -> BrowsePage {
        guard let media else {
            return BrowsePage(title: "Library", items: [MediaItem(title: "Albums", kind: "other", media: MediaRef(id: "hearth:albums", type: "folder"), playable: false, expandable: true)] + playlists.map(item))
        }
        if media.id == "hearth:albums" { return BrowsePage(title: "Albums", items: albums.map(item)) }
        guard let collection = collections.first(where: { $0.id == media.id }) else { return BrowsePage(title: "", items: []) }
        return BrowsePage(title: collection.title, items: collection.tracks.map { item($0, in: collection.id) })
    }

    static func search(_ query: String) -> SearchResult {
        let words = query.lowercased()
        let songs = albums.flatMap { album in album.tracks.filter { "\($0.title) \($0.artist)".lowercased().contains(words) }.map { item($0, in: album.id) } }
        let found = albums.filter { "\($0.title) \($0.subtitle ?? "")".lowercased().contains(words) }.map(item)
        let lists = playlists.filter { $0.title.lowercased().contains(words) }.map(item)
        return SearchResult(top: found.first ?? songs.first ?? lists.first, sections: ["track": songs, "album": found, "playlist": lists])
    }

    static func queue(after media: MediaRef?) -> [QueuedTrack] {
        guard let media, let list = tracks(in: media.type), let index = list.firstIndex(where: { $0.id == media.id }) else { return [] }
        return (1..<list.count).map { list[(index + $0) % list.count] }.map { QueuedTrack(title: $0.title, artist: $0.artist, artwork: $0.artwork, duration: $0.duration, uri: $0.id) }
    }
}
