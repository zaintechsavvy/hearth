import Foundation

struct ActivityEntry: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var at: String
    var deviceId: String?
    var name: String
    var room: String?
    var what: String
    var category: String
    var tone: String
    var by: String?
    var via: String?
    /// The icon picked on the device's tile, as the server found it.
    var icon: String?
    var group: [ActivityEntry]?
    var deviceIds: [String]?
    /// Each device in a line of several changing together and when it changed, newest first.
    var members: [ActivityMember]?
    /// Where the change was made: hearth, apple-home or home-assistant.
    var source: String?

    var date: Date { ISO8601.parse(at) ?? .distantPast }

    /// Where the change was made, "Apple Home" or "at the device", when the server knows.
    var place: String? {
        switch source {
        case "hearth": "Hearth"
        case "apple-home": "Apple Home"
        case "home-assistant": "Home Assistant"
        default: via
        }
    }

    /// Something switched on, opened, or set going, shown warm like a lit tile.
    var lit: Bool {
        let what = group?.first?.what ?? self.what
        return ["turned on", "opened", "unlocked", "started", "noticed", "came home"].contains { what.hasPrefix($0) }
    }
}

struct ActivityMember: Codable, Hashable, Sendable {
    var name: String
    var at: String

    var date: Date { ISO8601.parse(at) ?? .distantPast }
}

struct ActivityPage: Codable, Sendable {
    var entries: [ActivityEntry]
    var more: Bool
    var next: String?
}

enum ISO8601 {
    nonisolated(unsafe) private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let parsing = (fractional: Date.ISO8601FormatStyle(includingFractionalSeconds: true), plain: Date.ISO8601FormatStyle())

    static func parse(_ text: String) -> Date? { (try? parsing.fractional.parse(text)) ?? (try? parsing.plain.parse(text)) }
    static func string(_ date: Date) -> String { fractional.string(from: date) }
}
