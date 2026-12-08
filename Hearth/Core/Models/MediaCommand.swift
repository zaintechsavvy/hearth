import Foundation

/// The media player commands, encoded as the server's `DeviceCommand` JSON.
enum MediaCommand: Codable, Hashable, Sendable {
    case play, pause, next, previous
    case seek(Double)
    case volume(Double)
    case mute(Bool)
    case output(String)
    case shuffle(Bool)
    case `repeat`(RepeatMode)
    case join([String])
    case unjoin
    case playMedia(id: String, type: String, output: String?)

    static let types: Set<String> = ["media", "seek", "volume", "mute", "output", "shuffle", "repeat", "join", "unjoin", "playMedia"]

    private enum Key: String, CodingKey { case type, action, position, value, on, output, mode, members, id, mediaType }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        switch try c.decode(String.self, forKey: .type) {
        case "media":
            switch try c.decode(String.self, forKey: .action) {
            case "play": self = .play
            case "pause": self = .pause
            case "next": self = .next
            default: self = .previous
            }
        case "seek": self = .seek(try c.decode(Double.self, forKey: .position))
        case "volume": self = .volume(try c.decode(Double.self, forKey: .value))
        case "mute": self = .mute(try c.decode(Bool.self, forKey: .on))
        case "output": self = .output(try c.decode(String.self, forKey: .output))
        case "shuffle": self = .shuffle(try c.decode(Bool.self, forKey: .on))
        case "repeat": self = .repeat(try c.decode(RepeatMode.self, forKey: .mode))
        case "join": self = .join(try c.decode([String].self, forKey: .members))
        case "unjoin": self = .unjoin
        case "playMedia": self = .playMedia(id: try c.decode(String.self, forKey: .id), type: try c.decode(String.self, forKey: .mediaType), output: try c.decodeIfPresent(String.self, forKey: .output))
        case let type: throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unsupported command \(type)")
        }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .play, .pause, .next, .previous:
            try c.encode("media", forKey: .type)
            try c.encode(self == .play ? "play" : self == .pause ? "pause" : self == .next ? "next" : "previous", forKey: .action)
        case .seek(let position): try c.encode("seek", forKey: .type); try c.encode(position.rounded(), forKey: .position)
        case .volume(let value): try c.encode("volume", forKey: .type); try c.encode(value.rounded(), forKey: .value)
        case .mute(let on): try c.encode("mute", forKey: .type); try c.encode(on, forKey: .on)
        case .output(let output): try c.encode("output", forKey: .type); try c.encode(output, forKey: .output)
        case .shuffle(let on): try c.encode("shuffle", forKey: .type); try c.encode(on, forKey: .on)
        case .repeat(let mode): try c.encode("repeat", forKey: .type); try c.encode(mode, forKey: .mode)
        case .join(let members): try c.encode("join", forKey: .type); try c.encode(members, forKey: .members)
        case .unjoin: try c.encode("unjoin", forKey: .type)
        case .playMedia(let id, let type, let output):
            try c.encode("playMedia", forKey: .type); try c.encode(id, forKey: .id); try c.encode(type, forKey: .mediaType)
            try c.encodeIfPresent(output, forKey: .output)
        }
    }
}
