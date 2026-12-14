import Foundation

/// What the home's Spotify plays now, and where, as `/api/spotify/player` reports it.
struct Playback: Codable, Hashable, Sendable {
    var speaker: String?
    var volume: Double?
    var playing: Bool
    var title: String
    var artist: String?
    var album: String?
    var artwork: String?
    var position: Double
    var duration: Double?
    var shuffle: Bool
    var `repeat`: RepeatMode
    var media: MediaRef
}

struct QueuedTrack: Codable, Hashable, Sendable {
    var title: String
    var artist: String?
    var artwork: String?
    var duration: Double?
    var uri: String
}

/// Something in a music library: a song, album, playlist, artist, or a folder of them.
struct MediaItem: Codable, Hashable, Sendable, Identifiable {
    var title: String
    var subtitle: String?
    var kind: String
    var media: MediaRef
    var artwork: String?
    var playable: Bool
    var expandable: Bool
    var duration: Double?

    var id: String { "\(media.type)|\(media.id)" }
    var isFolder: Bool { kind == "other" && expandable && artwork == nil && !playable }
}

struct BrowsePage: Codable, Sendable {
    var title: String
    var items: [MediaItem]
    var note: String?
}

struct SearchResult: Codable, Sendable {
    var top: MediaItem?
    var sections: [String: [MediaItem]]
}

/// What played lately, or nil when Spotify needs connecting again to say.
struct RecentPlays: Codable, Sendable {
    var items: [MediaItem]
    var tracks: [MediaItem]
}

struct SpotifyStatus: Codable, Sendable {
    var linked: Bool
    var favourites: [String]
}

/// Spotify's own controls, as `/api/spotify/player` takes them.
struct SpotifyControl: Encodable, Sendable {
    var action: String
    var position: Double?
    var value: Double?
    var on: Bool?
    var mode: RepeatMode?
    var count: Int?

    init?(_ command: MediaCommand) {
        switch command {
        case .play: action = "play"
        case .pause: action = "pause"
        case .next: action = "next"
        case .previous: action = "previous"
        case .seek(let position): action = "seek"; self.position = max(0, position.rounded())
        case .volume(let value): action = "volume"; self.value = value.rounded()
        case .shuffle(let on): action = "shuffle"; self.on = on
        case .repeat(let mode): action = "repeat"; self.mode = mode
        default: return nil
        }
    }

    init(skip count: Int) {
        action = "skip"
        self.count = count
    }
}

/// What Spotify Connect lists now, how each integration wakes an idle Google Cast speaker, and which those are, as
/// `/api/spotify/speakers` reports them.
struct SpeakerWake: Codable, Sendable {
    var visible: [String]?
    var methods: [String: String?]
    var cast: [String]
}

struct SpotifyPlay: Encodable, Sendable {
    var media: MediaRef?
    var speakers: [String]
    var device: String?
    var shuffle = false
}

extension APIClient {
    func spotifyStatus() async throws -> SpotifyStatus { try await get("/api/v1/spotify") }

    func setFavouriteSpeaker(_ name: String, _ on: Bool) async throws {
        struct Body: Encodable { var name: String; var on: Bool }
        try await post("/api/v1/spotify/favourites", Body(name: name, on: on))
    }

    func playback() async throws -> Playback? { try await get("/api/spotify/player", as: Playback?.self) }

    func control(_ control: SpotifyControl) async throws { try await post("/api/spotify/player", control) }

    func queue() async throws -> [QueuedTrack]? {
        struct Reply: Decodable { var tracks: [QueuedTrack]? }
        return try await get("/api/spotify/queue", as: Reply.self).tracks
    }

    func recent() async throws -> RecentPlays? {
        struct Reply: Decodable { var items: [MediaItem]?; var tracks: [MediaItem]? }
        let reply = try await get("/api/spotify/recent", as: Reply.self)
        guard let items = reply.items else { return nil }
        return RecentPlays(items: items, tracks: reply.tracks ?? [])
    }

    func browse(_ media: MediaRef?) async throws -> BrowsePage {
        try await get("/api/spotify/browse" + (media.map { "?id=\(Self.query($0.id))&type=\(Self.query($0.type))" } ?? ""))
    }

    func search(_ query: String) async throws -> SearchResult { try await get("/api/spotify/search?q=\(Self.query(query))") }

    func play(_ body: SpotifyPlay) async throws { try await post("/api/spotify/play", body, timeout: 75) }

    func speakerWake() async throws -> SpeakerWake { try await get("/api/spotify/speakers") }

    func spotifyDevices() async throws -> [String] {
        struct Reply: Decodable { var names: [String] }
        return try await get("/api/spotify/devices", as: Reply.self).names
    }

    func playerQueue(_ deviceId: String, title: String?) async throws -> QueuedTrack? {
        struct Track: Decodable { var title: String; var artist: String? }
        struct Reply: Decodable { var next: Track? }
        let reply = try await get("/api/devices/\(Self.query(deviceId))/media?title=\(Self.query(title ?? ""))&queue=1", as: Reply.self)
        return reply.next.map { QueuedTrack(title: $0.title, artist: $0.artist, uri: "") }
    }
}
