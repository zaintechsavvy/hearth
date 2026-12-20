import Foundation

struct HomeSnapshot: Codable, Hashable, Sendable {
    var devices: [Device]
    var integrations: [IntegrationStatus]
    var cameras: [HomeCamera]
    var scenes: [HearthScene]
    var pages: [DashboardPage]
    var rooms: [String]
    var openMethod: String
    var pinLength: Int?
    var widgets: [WidgetItem]?
    var transitReady: Bool?
    var transitSample: Bool?
    var bedtime: Bedtime?
    var sun: SunTimes?
    /// The device a connection has for each Apple Home tile's accessory, by tile id.
    var twins: [String: String]?
    /// Apple Home devices muted in Activity that no tile keeps out, by the key the server writes their changes under.
    var appleQuiet: [String]?

    func device(_ id: String?) -> Device? {
        guard let id else { return nil }
        return devices.first { $0.id == id }
    }
}

struct IntegrationStatus: Codable, Hashable, Sendable {
    var id: String
    var name: String
    var ok: Bool
    var error: String?
    var deviceCount: Int?
    var kind: String?

    /// The Home Assistant the Hearth add-on runs inside, which the server connects through the Supervisor under this id.
    var hostsHearth: Bool { id.hasPrefix("supervisor-") }
}

struct HomeCamera: Codable, Hashable, Sendable {
    var id: String
    var name: String
}

struct DashboardPage: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var layout: [SavedTile]
}

struct SceneAction: Codable, Hashable, Sendable {
    var deviceId: String
    var command: DeviceCommand?

    private enum Key: String, CodingKey { case deviceId, command }

    init(deviceId: String, command: DeviceCommand?) {
        self.deviceId = deviceId
        self.command = command
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        deviceId = try c.decode(String.self, forKey: .deviceId)
        command = try? c.decode(DeviceCommand.self, forKey: .command)
    }
}

struct HearthScene: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var icon: String?
    var color: String?
    var actions: [SceneAction]

    static let defaultIcon = "clapperboard"
    static let defaultColor = "violet"
}

/// What `createScene` and `updateScene` take.
struct SceneInput: Codable {
    var name: String
    var icon: String?
    var color: String?
    var actions: [SceneAction]
}

struct SceneRun: Codable, Sendable {
    struct Failure: Codable, Sendable {
        var name: String
        var error: String
    }

    var ran: Int
    var failed: [Failure]
}

struct Account: Codable, Hashable, Sendable {
    var name: String
    var email: String
    var id: String?

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
}

/// Today's sunrise and sunset at the home's location, as `/api/home` sends them.
struct SunTimes: Codable, Hashable, Sendable {
    var sunrise: String
    var sunset: String
}
