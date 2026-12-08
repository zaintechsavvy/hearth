import Foundation

struct TodoItem: Codable, Hashable, Sendable, Identifiable {
    var uid: String
    var summary: String
    var done: Bool

    var id: String { uid }
}

struct HistoryPoint: Codable, Hashable, Sendable {
    var t: Double
    var v: Double

    var date: Date { Date(timeIntervalSince1970: t / 1000) }
}

struct DeviceHistory: Codable, Hashable, Sendable {
    var points: [HistoryPoint]
    var min: Double?
    var max: Double?
    var average: Double?
}

struct VacuumArea: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
}

struct VacuumAreas: Codable, Sendable {
    var areas: [VacuumArea]
}

struct PowerHistory: Codable, Sendable {
    struct Point: Codable, Sendable {
        var t: Double
        var v: Double
    }

    var points: [Point]

    /// Ports `lastRun`: the latest stretch above the threshold that lasted five minutes, or the one still going.
    func lastRun(_ threshold: Double) -> (start: Double, end: Double?)? {
        var index = points.count - 1
        while index >= 0 {
            while index >= 0, points[index].v <= threshold { index -= 1 }
            if index < 0 { return nil }
            let endIndex = index
            while index > 0, points[index - 1].v > threshold { index -= 1 }
            let start = points[index].t
            let end = endIndex == points.count - 1 ? nil : points[endIndex + 1].t
            if (end ?? points[endIndex].t) - start >= 300_000 || end == nil { return (start, end) }
            index -= 1
        }
        return nil
    }
}

/// Washers, dryers, and dishwashers: running and for how long, and "done, empty it" until someone does.
