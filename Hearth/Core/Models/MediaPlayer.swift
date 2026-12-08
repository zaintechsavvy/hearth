import Foundation

enum RepeatMode: String, Codable, Hashable, Sendable {
    case off, all, one

    var next: RepeatMode {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }
}

struct MediaRef: Codable, Hashable, Sendable {
    var id: String
    var type: String
}

struct MediaAbilities: Codable, Hashable, Sendable {
    var pause = false, seek = false, next = false, previous = false, volume = false, output = false
    var shuffle = false, `repeat` = false, group = false, play = false, queue = false, mute = false

    private enum Key: String, CodingKey { case pause, seek, next, previous, volume, output, shuffle, `repeat`, group, play, queue, mute }

    init() {}

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        func flag(_ key: Key) -> Bool { (try? c.decodeIfPresent(Bool.self, forKey: key)) ?? false }
        pause = flag(.pause); seek = flag(.seek); next = flag(.next); previous = flag(.previous); volume = flag(.volume); output = flag(.output)
        shuffle = flag(.shuffle); `repeat` = flag(.repeat); group = flag(.group); play = flag(.play); queue = flag(.queue); mute = flag(.mute)
    }
}

/// A speaker, receiver, or Spotify account, as the server's `MediaPlayerDevice` describes it.
struct MediaPlayer: Codable, Hashable, Sendable {
    var state: String
    var title: String?
    var artist: String?
    var album: String?
    var artwork: String?
    var position: Double?
    var positionAt: String?
    var duration: Double?
    var volume: Double?
    var muted: Bool?
    var outputs: [String]
    var output: String?
    var shuffle: Bool?
    var `repeat`: RepeatMode?
    var group: [String]
    var media: MediaRef?
    var platform: String?
    var can: MediaAbilities
    var sourceName: String?
    var auxiliary: Bool?
}

typealias Player = Entity<MediaPlayer>

extension Entity where State == MediaPlayer {
    var playing: Bool { fields.state == "playing" }

    /// Where the track is at `now`: the reported position plus the time it has played since.
    func livePosition(at now: Date = Date()) -> Double? {
        guard let position = fields.position else { return nil }
        let elapsed = playing ? fields.positionAt.flatMap(ISO8601.parse).map { max(0, now.timeIntervalSince($0)) } ?? 0 : 0
        return fields.duration.map { min(position + elapsed, $0) } ?? position + elapsed
    }

    /// What a command leaves behind, as `applyCommand` predicts it. A command the player already shows changes nothing.
    func applying(_ command: MediaCommand, at now: Date = Date()) -> Player {
        var next = self
        switch command {
        case .play, .pause:
            let state = command == .play ? "playing" : "paused"
            guard fields.state != state else { return self }
            next.position = livePosition(at: now)
            next.positionAt = ISO8601.string(now)
            next.state = state
        case .seek(let position):
            if let live = livePosition(at: now), abs(live - position) < 2 { return self }
            next.position = position
            next.positionAt = ISO8601.string(now)
        case .volume(let value): next.volume = min(100, max(0, value))
        case .mute(let on): next.muted = on
        case .output(let output): next.output = output
        case .shuffle(let on): next.shuffle = on
        case .repeat(let mode): next.repeat = mode
        case .join(let members):
            var seen = Set<String>()
            next.group = ([base.id] + fields.group + members).filter { seen.insert($0).inserted }
        case .unjoin: next.group = []
        case .playMedia(_, _, let output):
            next.state = "playing"
            next.output = output ?? fields.output
        case .next, .previous: return self
        }
        return next
    }
}
