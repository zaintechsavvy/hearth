import Foundation

/// Ports `fan-timer.ts`: the fan slider's stops as the minutes a `thermostatFanTimer` command takes, from 0, which hands
/// the fan back to the thermostat, through timed runs to nil, which runs it until it is turned off.
enum FanTimer {
    static let stops: [Int?] = [0, 10, 30, 60, 120, 240, 480, 720, nil]

    static func rest(_ modes: [String]) -> String? { modes.first { $0 == "auto" } ?? modes.first { $0 == "off" } }

    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    static func minutesLeft(_ until: String?, now: Date = Date()) -> Int? {
        guard let end = until.flatMap(ISO8601.parse) else { return nil }
        let left = end.timeIntervalSince(now)
        return left > 0 ? max(1, Int((left / 60).rounded())) : nil
    }

    static func label(_ index: Int) -> String {
        guard let minutes = stops[index] else { return "Until I turn it off" }
        return minutes == 0 ? "Off" : duration(minutes)
    }

    static func mark(_ index: Int) -> String {
        guard let minutes = stops[index] else { return "∞" }
        return minutes == 0 ? "Off" : duration(minutes).replacingOccurrences(of: " min", with: "m").replacingOccurrences(of: " h", with: "h")
    }

    static func index(mode: String?, left: Int?) -> Int {
        guard mode == "on" else { return 0 }
        guard let left else { return stops.count - 1 }
        return (1..<stops.count - 1).min { abs((stops[$0] ?? 0) - left) < abs((stops[$1] ?? 0) - left) } ?? 1
    }
}
