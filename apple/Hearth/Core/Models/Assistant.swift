import Foundation

struct AssistantStatus: Codable, Sendable {
    var configured: Bool
    var label: String?
}

struct AssistantTurn: Codable, Hashable, Sendable {
    var role: String
    var text: String
}

struct AssistantReply: Codable, Sendable {
    struct Action: Codable, Hashable, Sendable {
        var deviceId: String
        var name: String
        var summary: String
        var ok: Bool
    }

    var reply: String
    var actions: [Action]
}
