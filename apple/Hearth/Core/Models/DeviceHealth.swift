import Foundation

/// Ports `health.ts`: devices that are offline, longest gone first, then batteries under `lowBattery`, emptiest first.
enum DeviceHealth {
    static let lowBattery = 20.0

    enum Problem: Hashable {
        case offline(since: Date?)
        case battery(Double)
    }

    struct Issue: Hashable, Identifiable {
        var device: Device
        var problem: Problem
        var id: String { device.id }
    }

    /// A battery reading's own value, or the level its integration reports on it. A person's phone is not the home's.
    static func battery(_ device: Device) -> Double? {
        switch device {
        case .sensor(let e) where e.sensorClass == "battery": e.unit == nil || e.unit == "%" ? e.value : nil
        case .person: nil
        default: device.base.batteryLevel
        }
    }

    static func issues(_ devices: [Device]) -> [Issue] {
        let offline = devices
            .filter { !$0.available && $0.base.isAuxiliary != true }
            .map { Issue(device: $0, problem: .offline(since: $0.base.changedAt.flatMap(ISO8601.parse))) }
            .sorted { since($0) < since($1) }
        let low = devices
            .compactMap { device in device.available ? battery(device).flatMap { $0 < lowBattery ? Issue(device: device, problem: .battery($0)) : nil } : nil }
            .sorted { level($0) < level($1) }
        return offline + low
    }

    static func detail(_ issue: Issue, now: Date = Date()) -> String {
        switch issue.problem {
        case .battery(let level): "Battery \(Int(level.rounded()))%"
        case .offline(let since?): "Offline · last seen \(RelativeTime.string(since, now: now))"
        case .offline: "Offline"
        }
    }

    private static func since(_ issue: Issue) -> Date {
        if case .offline(let since?) = issue.problem { since } else { .distantFuture }
    }

    private static func level(_ issue: Issue) -> Double {
        if case .battery(let level) = issue.problem { level } else { 0 }
    }
}
