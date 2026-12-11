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
    var group: [ActivityEntry]?
    var deviceIds: [String]?
    /// Each device in a line of several changing together and when it changed, newest first.
    var members: [ActivityMember]?

    var date: Date { ISO8601.parse(at) ?? .distantPast }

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
    nonisolated(unsafe) private static let plain = ISO8601DateFormatter()

    static func parse(_ text: String) -> Date? { fractional.date(from: text) ?? plain.date(from: text) }
    static func string(_ date: Date) -> String { fractional.string(from: date) }
}
