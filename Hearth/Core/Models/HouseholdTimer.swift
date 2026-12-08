import Foundation

/// A household timer from the snapshot's widget items: `endsAt` is set while it runs.
struct HouseholdTimer: Hashable, Sendable {
    var id: String
    var label: String
    var endsAt: Date?
}

/// Reads only the timers out of a snapshot's `widgets`.
struct TimerFeed: Decodable {
    private struct Item: Decodable {
        struct Fields: Decodable {
            var label: String?
            var endsAt: String?
        }

        var id: String
        var kind: String
        var data: Fields?
    }

    var timers: [HouseholdTimer]

    init(from decoder: any Decoder) throws {
        enum Key: String, CodingKey { case widgets }
        let items = try decoder.container(keyedBy: Key.self).decodeIfPresent([Item].self, forKey: .widgets) ?? []
        timers = items.filter { $0.kind == "timer" }.map { HouseholdTimer(id: $0.id, label: $0.data?.label ?? "Timer", endsAt: $0.data?.endsAt.flatMap(ISO8601.parse)) }
    }
}
