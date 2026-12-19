import Foundation

/// What Settings shows, as `/api/v1/settings` sends it.
struct HomeSettings: Codable, Hashable, Sendable {
    struct Integration: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var name: String
        var kind: String
        var address: String?
        var locked: Bool?
    }

    struct Camera: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var name: String
        var host: String
    }

    struct Named: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var name: String
    }

    struct Calendar: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var name: String
        var color: String
        var host: String
    }

    struct Member: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var name: String
        var email: String
        var role: String
        var pages: [String]?
    }

    struct Invite: Codable, Hashable, Sendable, Identifiable {
        var code: String
        var role: String
        var expiresAt: String
        var id: String { code }
    }

    struct Security: Codable, Hashable, Sendable {
        var method: String
        var hasPin: Bool
    }

    struct Alerts: Codable, Hashable, Sendable {
        var doorbell, safety, locks, timers, medications: Bool
        var openMinutes: Int
    }

    struct Spotify: Codable, Hashable, Sendable {
        var clientId: String
        var fromEnv: Bool
        var account: String?
        var linked: Bool
        var redirectUri: String
    }

    var role: String
    var ownerName: String
    var integrations: [Integration]
    var cameras: [Camera]
    var relayUrl: String
    var homeAssistants: [Named]
    var calendars: [Calendar]
    var members: [Member]
    var invites: [Invite]
    var pages: [Named]
    var security: Security
    var alerts: Alerts
    var shareBackground: Bool
    var spotify: Spotify
    var awayAddress: String?

    var owner: Bool { role == "owner" }
}

/// What Good night does, as the server's `BedtimeSettings`.
struct Bedtime: Codable, Hashable, Sendable {
    var locks, doors, lights, alarm, openings: String
    var turnOn, turnOff, keep: [String]

    static let none = Bedtime(locks: "skip", doors: "skip", lights: "skip", alarm: "skip", openings: "skip", turnOn: [], turnOff: [], keep: [])
    static let usual = Bedtime(locks: "do", doors: "do", lights: "do", alarm: "do", openings: "check", turnOn: [], turnOff: [], keep: [])

    var chosen: Bool { [locks, doors, lights, alarm, openings].contains { $0 != "skip" } || !turnOn.isEmpty || !turnOff.isEmpty }
}

/// A `/api/v1` change's answer: anything it made.
struct ActionReply: Decodable, Sendable {
    var id: String?
    var code: String?
    var url: String?
    var ticket: String?
}
