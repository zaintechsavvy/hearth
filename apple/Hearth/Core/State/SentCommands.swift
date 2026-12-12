import Foundation

/// Commands sent from the app or an intent, kept in the app group so a control reading the home from the server shows
/// each change from the tap on. The server reports a device as it was for a moment after a command, and a control
/// reloads as soon as its intent returns, so without this it shows the old state until the next reload.
enum SentCommands {
    static let settle: TimeInterval = 8
    private static let key = "sentCommands"

    private struct Sent: Codable {
        var command: DeviceCommand
        var at: Date
    }

    static func record(_ command: DeviceCommand, for deviceId: String) {
        stored[deviceId] = Sent(command: command, at: Date())
    }

    static func forget(_ command: DeviceCommand, for deviceId: String) {
        if stored[deviceId]?.command == command { stored[deviceId] = nil }
    }

    /// The home with each command still settling shown done, until the server reports it or `settle` lapses.
    static func apply(to snapshot: HomeSnapshot) -> HomeSnapshot {
        let sent = stored
        guard !sent.isEmpty else { return snapshot }
        let now = Date()
        var result = snapshot, pending = sent.filter { now.timeIntervalSince($0.value.at) < settle }
        for (index, device) in snapshot.devices.enumerated() {
            guard let command = pending[device.id]?.command else { continue }
            if device.reflects(command) { pending[device.id] = nil } else { result.devices[index] = device.applying(command) }
        }
        if pending.count != sent.count { stored = pending }
        return result
    }

    private static var stored: [String: Sent] {
        get { AppGroup.defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Sent].self, from: $0) } ?? [:] }
        set { AppGroup.defaults.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }
}

extension Device {
    /// Whether the device as reported already shows the command, or is on its way there.
    func reflects(_ command: DeviceCommand) -> Bool {
        if case .light(let light) = self, case .brightness(let value) = command { return light.on && abs(light.brightness - value) <= 1 }
        if case .cover(let cover) = self, case .cover(let action) = command, cover.state == ["open": "open", "close": "closed"][action] { return true }
        return applying(command) == self
    }
}
