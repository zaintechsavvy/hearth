import Foundation

/// A sensitive widget or control button after its first tap: armed for a few seconds, in which a second tap performs
/// it. Kept in the app group, so every widget and control showing the device shows it armed, and a lapsed one never acts.
enum ArmedAction {
    static let window: TimeInterval = 4
    /// How long after the ring empties a second tap still counts, since a widget redraws a moment after its timeline says.
    private static let grace: TimeInterval = 1
    private static let key = "armedActions"

    static func id(_ deviceId: String, _ action: DeviceActionIntent.Action) -> String { "\(deviceId)|\(action.rawValue)" }

    static func expiry(_ id: String, now: Date = Date()) -> Date? {
        guard let at = stored[id].map(Date.init(timeIntervalSince1970:)), at > now else { return nil }
        return at
    }

    static func expiry(_ deviceId: String, _ action: DeviceActionIntent.Action) -> Date? { expiry(id(deviceId, action)) }

    @discardableResult
    static func arm(_ id: String) -> Date {
        let now = Date(), at = now.addingTimeInterval(window)
        stored = stored.filter { $0.value + grace > now.timeIntervalSince1970 }.merging([id: at.timeIntervalSince1970]) { $1 }
        return at
    }

    /// Whether `id` is armed now, disarming it either way.
    static func take(_ id: String) -> Bool {
        defer { stored[id] = nil }
        return expiry(id, now: Date().addingTimeInterval(-grace)) != nil
    }

    private static var stored: [String: Double] {
        get { AppGroup.defaults.dictionary(forKey: key) as? [String: Double] ?? [:] }
        set { AppGroup.defaults.set(newValue, forKey: key) }
    }
}
