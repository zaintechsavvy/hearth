import Foundation

/// The demo home's music: three speakers, one a Google speaker asleep until Spotify wakes it, a small library with abstract gradient covers, and playback that runs on the device.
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
        ("Slow Tide", "Harbor Lights", [("Slow Tide", 222), ("Lanterns", 201), ("Low Water", 238), ("Salt Air", 189), ("Harbour Wall", 254), ("Breakwater", 231), ("Lighthouse Keeper", 268)]),
        ("Paper Planes in June", "Margo Vale", [("Paper Planes in June", 245), ("Kite String", 198), ("Sunroom", 212), ("Open Window", 231), ("Lemonade Stand", 187), ("Ribbons", 224)]),
        ("Night Bus", "The Quiet Hours", [("Night Bus", 198), ("Last Stop", 224), ("Sodium Light", 207), ("Rain on Glass", 243), ("Terminal", 256), ("Home by Four", 219)]),
        ("Fieldnotes", "Ada Rowe", [("Fieldnotes", 176), ("Hedgerow", 204), ("Morning Frost", 191), ("Pressed Flowers", 219), ("Wren", 183), ("Long Grass", 236)]),
        ("Copper Sky", "Juniper Lane", [("Copper Sky", 214), ("Canyon Road", 247), ("Dust and Gold", 203), ("Mesa", 229), ("Sundown Motel", 258)]),
        ("Glasshouse", "Nova Reed", [("Glasshouse", 201), ("Fern", 188), ("Condensation", 232), ("Orchid", 215), ("Skylight", 244)]),
        ("Polaroid Summer", "The Weekend Kids", [("Polaroid Summer", 193), ("Sprinkler", 176), ("Ice Cream Truck", 202), ("Pool Lights", 221), ("Last Day of August", 249)]),
        ("Deep Blue Hours", "Ilse Marr", [("Deep Blue Hours", 274), ("Undertow", 239), ("Moon Pool", 251), ("Night Swim", 226), ("Tidal", 262)]),
        ("Velvet Static", "Lumen", [("Velvet Static", 208), ("Afterglow", 223), ("Cassette", 197), ("Neon Haze", 241), ("Slow Motion", 230)]),
        ("Orchard", "Fen & Fable", [("Orchard", 199), ("Cider Press", 212), ("Windfall", 186), ("Bramble", 224), ("Harvest Moon", 247)]),
        ("Small Towns", "Wilder Coast", [("Small Towns", 207), ("Main Street", 194), ("Water Tower", 228), ("Porch Swing", 213), ("County Line", 239)]),
        ("Orbit", "Kaleida", [("Orbit", 236), ("Satellite", 219), ("Weightless", 247), ("Perigee", 205), ("Splashdown", 262)]),
    ]

    private static func cover(_ number: Int) -> String { "/demo/covers/\(number).svg" }

    /// The song the living room is playing when the demo opens, at the top of Liked songs so Next and Previous have somewhere to go.
    private static let featured = Collection(id: "demo:album:featured", title: "Me + You", subtitle: "The Kid LAROI", kind: "album", artwork: "/demo/covers/me-you.jpg", tracks: [
        Track(id: "demo:track:featured", title: "Me + You", artist: "The Kid LAROI", album: "Me + You", duration: 170, artwork: "/demo/covers/me-you.jpg"),
    ])

    private static let albums: [Collection] = records.enumerated().map { index, record in
        let art = cover(index < 10 ? index + 1 : index + 6)
        return Collection(id: "demo:album:\(index)", title: record.title, subtitle: record.artist, kind: "album", artwork: art, tracks: record.songs.enumerated().map { number, song in
            Track(id: "demo:track:\(index):\(number)", title: song.0, artist: record.artist, album: record.title, duration: song.1, artwork: art)
        })
    } + [featured]

    private static func pick(_ picks: [(Int, Int)]) -> [Track] { picks.map { albums[$0.0].tracks[$0.1] } }

    private static let playlists: [Collection] = [
        Collection(id: "demo:playlist:liked", title: "Liked songs", kind: "playlist", tracks: featured.tracks + pick([(2, 0), (0, 1), (3, 2), (1, 0), (7, 1), (4, 2), (8, 1), (5, 3), (9, 0), (6, 4)])),
        Collection(id: "demo:playlist:0", title: "Sunday morning", subtitle: "Alex", kind: "playlist", artwork: cover(13), tracks: pick([(1, 2), (3, 0), (0, 3), (5, 1), (1, 3), (3, 3), (9, 2), (6, 0)])),
        Collection(id: "demo:playlist:1", title: "Late drives", subtitle: "Sam", kind: "playlist", artwork: cover(14), tracks: pick([(2, 1), (0, 0), (8, 0), (2, 2), (7, 3), (4, 4), (0, 4), (8, 3)])),
        Collection(id: "demo:playlist:2", title: "Focus", subtitle: "Alex", kind: "playlist", artwork: cover(15), tracks: pick([(3, 1), (0, 2), (5, 2), (3, 2), (7, 0), (1, 1), (9, 3)])),
        Collection(id: "demo:playlist:3", title: "Rainy day", subtitle: "Sam", kind: "playlist", artwork: cover(11), tracks: pick([(2, 3), (7, 2), (3, 4), (5, 4), (0, 5), (9, 1)])),
        Collection(id: "demo:playlist:4", title: "Vinyl evenings", subtitle: "Alex", kind: "playlist", artwork: cover(12), tracks: pick([(8, 2), (4, 0), (0, 6), (6, 3), (2, 5), (7, 4), (1, 5)])),
    ]

    private static var collections: [Collection] { albums + playlists }

    private static func item(_ collection: Collection) -> MediaItem {
        MediaItem(title: collection.title, subtitle: collection.subtitle, kind: collection.kind, media: MediaRef(id: collection.id, type: collection.kind), artwork: collection.artwork, playable: true, expandable: true)
    }

    private static func item(_ track: Track, in context: String) -> MediaItem {
        MediaItem(title: track.title, subtitle: track.artist, kind: "track", media: MediaRef(id: track.id, type: context), artwork: track.artwork, playable: true, expandable: false, duration: track.duration)
    }

    /// A demo album or playlist by id, which `-libraryOpen` opens for screenshots.
    static func collection(_ id: String) -> MediaItem? { collections.first { $0.id == id }.map(item) }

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
        let first = featured.tracks[0]
        var withOutputs = can
        withOutputs.output = true
        var cast = can
        cast.group = false; cast.queue = false; cast.shuffle = false; cast.repeat = false
        return [
            .mediaPlayer(Entity(base: DeviceBase(id: "\(integration):music", integrationId: integration, name: "Music", room: "Living room", available: true), state: MediaPlayer(
                state: "playing", title: first.title, artist: first.artist, album: first.album, artwork: first.artwork, position: 52, positionAt: ISO8601.string(Date()), duration: first.duration,
                volume: 35, outputs: ["Living room speaker", "AirPods Pro", "Bose SoundLink Flex"], output: "Living room speaker", shuffle: false, repeat: .off, group: [],
                media: MediaRef(id: first.id, type: playlists[0].id), can: withOutputs))),
            .mediaPlayer(Entity(base: DeviceBase(id: "\(integration):kitchen-speaker", integrationId: integration, name: "Kitchen speaker", room: "Kitchen", available: true), state: MediaPlayer(
                state: "idle", volume: 50, outputs: [], shuffle: false, repeat: .off, group: [], can: can))),
            .mediaPlayer(Entity(base: DeviceBase(id: "\(integration):bedroom-mini", integrationId: integration, name: "Bedroom mini", room: "Bedroom", available: true), state: MediaPlayer(
                state: "off", volume: 30, outputs: [], group: [], platform: "cast", can: cast))),
        ]
    }

    private static func tile(_ id: String, _ device: String, _ size: TileSize, _ cell: (Int, Int), _ variant: String? = nil) -> SavedTile {
        SavedTile(id: "tile-\(id)", kind: "media_player", link: "demo:\(device)", size: size, options: variant.map { ["variant": .string($0)] }, at: ["8": Cell(column: cell.0, row: cell.1)])
    }

    static let page = DashboardPage(id: "music", name: "Music", layout: [
        tile("player", "music", TileSize(4, 2), (0, 0)),
        tile("upnext", "music", TileSize(4, 2), (4, 0), "upnext"),
        tile("album", "music", TileSize(2, 2), (0, 2)),
        tile("bar", "music", TileSize(4, 1), (2, 2)),
        tile("recent", "music", TileSize(4, 1), (2, 3), "recent"),
        tile("kitchen", "kitchen-speaker", TileSize(2, 2), (6, 2)),
        tile("bedroom", "bedroom-mini", TileSize(2, 2), (0, 4)),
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
        RecentPlays(items: [albums[2], playlists[2], albums[0], playlists[1], albums[7], playlists[3], albums[4], albums[8]].map(item), tracks: [
            item(albums[2].tracks[0], in: albums[2].id), item(albums[0].tracks[1], in: albums[0].id), item(albums[3].tracks[2], in: albums[3].id), item(albums[7].tracks[1], in: albums[7].id),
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
