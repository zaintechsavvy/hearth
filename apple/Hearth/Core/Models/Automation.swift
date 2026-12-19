import Foundation

/// A rule as `automations/types.ts` has it. Fields a trigger, condition, or action type does not use stay nil, so they are never sent.
struct Automation: Codable, Hashable, Sendable, Identifiable {
    struct Match: Codable, Hashable, Sendable {
        var `is`: String
        var value: Double?
    }

    struct Trigger: Codable, Hashable, Sendable {
        var type: String
        var at: String?
        var days: [Int]?
        var event: String?
        var offset: Int?
        var deviceId: String?
        var match: Match?
        var forMinutes: Int?

        static func time(_ at: String = "07:00", days: [Int] = []) -> Trigger { Trigger(type: "time", at: at, days: days) }
        static func sun(_ event: String = "sunset", offset: Int = 0, days: [Int] = []) -> Trigger { Trigger(type: "sun", days: days, event: event, offset: offset) }
        static func device(_ id: String, _ match: Match, forMinutes: Int = 0) -> Trigger { Trigger(type: "device", deviceId: id, match: match, forMinutes: forMinutes) }
    }

    struct Condition: Codable, Hashable, Sendable {
        var type: String
        var after: String?
        var before: String?
        var when: String?
        var deviceId: String?
        var match: Match?
    }

    struct Action: Codable, Hashable, Sendable {
        var type: String
        var deviceId: String?
        var command: DeviceCommand?
        var sceneId: String?
        var title: String?
        var body: String?
        var seconds: Int?

        private enum Key: String, CodingKey { case type, deviceId, command, sceneId, title, body, seconds }

        init(type: String, deviceId: String? = nil, command: DeviceCommand? = nil, sceneId: String? = nil, title: String? = nil, body: String? = nil, seconds: Int? = nil) {
            self.type = type
            self.deviceId = deviceId
            self.command = command
            self.sceneId = sceneId
            self.title = title
            self.body = body
            self.seconds = seconds
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            type = try c.decode(String.self, forKey: .type)
            deviceId = try c.decodeIfPresent(String.self, forKey: .deviceId)
            command = try? c.decodeIfPresent(DeviceCommand.self, forKey: .command)
            sceneId = try c.decodeIfPresent(String.self, forKey: .sceneId)
            title = try c.decodeIfPresent(String.self, forKey: .title)
            body = try c.decodeIfPresent(String.self, forKey: .body)
            seconds = try c.decodeIfPresent(Int.self, forKey: .seconds)
        }
    }

    /// What `saveAutomation` takes.
    struct Input: Codable {
        var name: String
        var icon: String?
        var color: String?
        var enabled: Bool
        var trigger: Trigger
        var conditions: [Condition]
        var actions: [Action]
    }

    var id: String
    var name: String
    var icon: String?
    var color: String?
    var enabled: Bool
    var trigger: Trigger
    var conditions: [Condition] = []
    var actions: [Action]
    var lastRun: String?
    var snoozedUntil: String?

    var input: Input { Input(name: name, icon: icon, color: color, enabled: enabled, trigger: trigger, conditions: conditions, actions: actions) }
    var isNew: Bool { id.isEmpty }
}

struct HomeLocation: Codable, Hashable, Sendable {
    var name: String
    var latitude: Double
    var longitude: Double
}

struct AutomationList: Codable, Sendable {
    var automations: [Automation]
    var location: HomeLocation?
    var sun: SunTimes?
}
