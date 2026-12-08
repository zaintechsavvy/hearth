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

    var date: Date { ISO8601.parse(at) ?? .distantPast }

    /// Something switched on, opened, or set going, shown warm like a lit tile.
    var lit: Bool {
        let what = group?.first?.what ?? self.what
        return ["turned on", "opened", "unlocked", "started", "noticed", "came home"].contains { what.hasPrefix($0) }
    }
}

struct ActivityPage: Codable, Sendable {
    var entries: [ActivityEntry]
    var more: Bool
    var next: String?
}

struct Automation: Codable, Hashable, Sendable, Identifiable {
    struct Trigger: Codable, Hashable, Sendable {
        struct Match: Codable, Hashable, Sendable {
            var `is`: String
            var value: Double?
        }

        var type: String
        var at: String?
        var days: [Int]?
        var event: String?
        var offset: Int?
        var deviceId: String?
        var match: Match?
        var forMinutes: Int?
    }

    struct Action: Codable, Hashable, Sendable {
        var type: String
    }

    var id: String
    var name: String
    var enabled: Bool
    var trigger: Trigger
    var actions: [Action]
    var lastRun: String?
}

struct AutomationList: Codable, Sendable {
    var automations: [Automation]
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
