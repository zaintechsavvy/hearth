import ActivityKit
import AppIntents
import Foundation

/// One Live Activity: a garage door moving or left open, a fan timer, a doorbell ring, or a household timer.
struct HearthActivity: ActivityAttributes {
    enum Kind: String, Codable, Hashable, Sendable { case garage, fanTimer, doorbell, timer }

    struct ContentState: Codable, Hashable, Sendable {
        var state: String
        var since: Date
        var endsAt: Date?
        var moving = false
    }

    var kind: Kind
    var sourceId: String
    var name: String
}

/// Closes the garage from its Live Activity. Closing never needs confirming, so it runs without opening the app.
struct CloseGarageActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Close the garage"
    static let isDiscoverable = false

    @Parameter(title: "Door") var deviceId: String

    init() {}
    init(deviceId: String) { self.deviceId = deviceId }

    func perform() async throws -> some IntentResult {
        try await HomeService.send(deviceId, .cover("close"))
        return .result()
    }
}
