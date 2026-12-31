import Foundation

struct DeviceBase: Codable, Hashable, Sendable {
    var id: String
    var integrationId: String
    var name: String
    var room: String?
    var available: Bool
    var changedAt: String?
    var quiet: Bool?
    /// A settings or diagnostic entity, or one hidden in its source.
    var isAuxiliary: Bool?
    /// Its battery in percent, when the integration reports one on the device itself.
    var batteryLevel: Double?
    /// The integration's own kind, when Hearth shows an on/off device as another.
    var sourceKind: String?
    /// What the integration calls it, when it was renamed in Hearth.
    var sourceName: String?
    /// Not heard from since launch, so what it shows is only how it was last seen. Never sent or kept.
    var unknown = false

    private enum CodingKeys: String, CodingKey { case id, integrationId, name, room, available, changedAt, quiet, sourceKind, sourceName, isAuxiliary = "auxiliary", batteryLevel = "battery" }
}

/// One device kind's own fields, decoded from the same JSON object as its `DeviceBase`.
@dynamicMemberLookup
struct Entity<State: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    var base: DeviceBase
    var fields: State

    init(base: DeviceBase, state: State) {
        self.base = base
        fields = state
    }

    init(from decoder: any Decoder) throws {
        base = try DeviceBase(from: decoder)
        fields = try State(from: decoder)
    }

    func encode(to encoder: any Encoder) throws {
        try base.encode(to: encoder)
        try fields.encode(to: encoder)
    }

    subscript<T>(dynamicMember path: WritableKeyPath<State, T>) -> T {
        get { fields[keyPath: path] }
        set { fields[keyPath: path] = newValue }
    }

    subscript<T>(dynamicMember path: KeyPath<DeviceBase, T>) -> T { base[keyPath: path] }
}

struct HueSaturation: Codable, Hashable, Sendable {
    var hue: Double
    var saturation: Double
}

struct KelvinRange: Codable, Hashable, Sendable {
    var min: Double
    var max: Double
}

struct Light: Codable, Hashable, Sendable {
    var on: Bool
    var dimmable: Bool
    var brightness: Double
    var supportsColor: Bool
    var color: HueSaturation?
    var colorMode: String?
    var temperatureRange: KelvinRange?
    var temperature: Double?
}

struct Switch: Codable, Hashable, Sendable {
    var on: Bool
}

struct Fan: Codable, Hashable, Sendable {
    var on: Bool
    var adjustable: Bool
    var speed: Double
}

struct Thermostat: Codable, Hashable, Sendable {
    var unit: String
    var current: Double?
    var target: Double?
    var min: Double
    var max: Double
    var step: Double
    var mode: String
    var modes: [String]
    var action: String?
    var humidity: Double?
    var preset: String?
    var presets: [String]
    var fanMode: String?
    var fanModes: [String]
    var fanTimer: String?
    var fanUntil: String?
}

struct Lock: Codable, Hashable, Sendable {
    var state: String
}

struct Cover: Codable, Hashable, Sendable {
    var coverClass: String
    var state: String
    var position: Double?
    var canStop: Bool
    var canSetPosition: Bool
}

struct BinarySensor: Codable, Hashable, Sendable {
    var sensorClass: String
    var active: Bool
}

struct Sensor: Codable, Hashable, Sendable {
    var sensorClass: String
    var value: Double?
    var unit: String?
}

struct Event: Codable, Hashable, Sendable {
    var eventClass: String
    var last: String?
    var presses: [String]?
    var camera: String?
    var hideListen: Bool?
}

struct SceneEntity: Codable, Hashable, Sendable {
    var variant: String
}

struct Person: Codable, Hashable, Sendable {
    var home: Bool
    var place: String?
    var picture: String?
    var since: String?
    var battery: Double?
}

struct Vacuum: Codable, Hashable, Sendable {
    struct Can: Codable, Hashable, Sendable {
        var start, pause, stop, dock, locate, spot, areas: Bool
    }

    var state: String
    var battery: Double?
    var fanSpeed: String?
    var fanSpeeds: [String]
    var can: Can
}

struct Alarm: Codable, Hashable, Sendable {
    var state: String
    var modes: [String]
    var codeFormat: String?
    var codeToArm: Bool
}

struct Todo: Codable, Hashable, Sendable {
    struct Can: Codable, Hashable, Sendable {
        var add, remove, check: Bool
    }

    var open: Int
    var can: Can
}

/// The server's `Device` union. Kinds the app does not draw yet, or that fail to decode, keep their shared fields.
enum Device: Hashable, Sendable, Identifiable {
    case light(Entity<Light>)
    case `switch`(Entity<Switch>)
    case fan(Entity<Fan>)
    case thermostat(Entity<Thermostat>)
    case lock(Entity<Lock>)
    case cover(Entity<Cover>)
    case binarySensor(Entity<BinarySensor>)
    case sensor(Entity<Sensor>)
    case event(Entity<Event>)
    case scene(Entity<SceneEntity>)
    case person(Entity<Person>), vacuum(Entity<Vacuum>), alarm(Entity<Alarm>), todo(Entity<Todo>)
    case mediaPlayer(Entity<MediaPlayer>)
    case other(kind: String, DeviceBase)

    var base: DeviceBase {
        switch self {
        case .light(let e): e.base
        case .switch(let e): e.base
        case .fan(let e): e.base
        case .thermostat(let e): e.base
        case .lock(let e): e.base
        case .cover(let e): e.base
        case .binarySensor(let e): e.base
        case .sensor(let e): e.base
        case .event(let e): e.base
        case .scene(let e): e.base
        case .person(let e): e.base
        case .vacuum(let e): e.base
        case .alarm(let e): e.base
        case .todo(let e): e.base
        case .mediaPlayer(let e): e.base
        case .other(_, let base): base
        }
    }

    var kind: String {
        switch self {
        case .light: "light"
        case .switch: "switch"
        case .fan: "fan"
        case .thermostat: "thermostat"
        case .lock: "lock"
        case .cover: "cover"
        case .binarySensor: "binary_sensor"
        case .sensor: "sensor"
        case .event: "event"
        case .scene: "scene"
        case .person: "person"
        case .vacuum: "vacuum"
        case .alarm: "alarm"
        case .todo: "todo"
        case .mediaPlayer: "media_player"
        case .other(let kind, _): kind
        }
    }

    var id: String { base.id }
    var name: String { base.name }
    var room: String? { base.room }
    var available: Bool { base.available }
    var unknown: Bool { base.unknown }

    func inRoom(_ room: String?) -> Device { updatingBase { $0.room = room } }

    /// Renamed in Hearth, or back to the integration's name when `name` is nil.
    func named(_ name: String?) -> Device {
        updatingBase { base in
            let source = base.sourceName ?? base.name
            base.name = name ?? source
            base.sourceName = name == nil || name == source ? nil : source
        }
    }

    func changed(at date: Date) -> Device { updatingBase { $0.changedAt = ISO8601.string(date) } }

    func unknown(_ unknown: Bool) -> Device { self.unknown == unknown ? self : updatingBase { $0.unknown = unknown } }

    private func updatingBase(_ change: (inout DeviceBase) -> Void) -> Device {
        func updated<S>(_ entity: Entity<S>) -> Entity<S> { var entity = entity; change(&entity.base); return entity }
        switch self {
        case .light(let e): return .light(updated(e))
        case .switch(let e): return .switch(updated(e))
        case .fan(let e): return .fan(updated(e))
        case .thermostat(let e): return .thermostat(updated(e))
        case .lock(let e): return .lock(updated(e))
        case .cover(let e): return .cover(updated(e))
        case .binarySensor(let e): return .binarySensor(updated(e))
        case .sensor(let e): return .sensor(updated(e))
        case .event(let e): return .event(updated(e))
        case .scene(let e): return .scene(updated(e))
        case .mediaPlayer(let e): return .mediaPlayer(updated(e))
        case .person(let e): return .person(updated(e))
        case .vacuum(let e): return .vacuum(updated(e))
        case .alarm(let e): return .alarm(updated(e))
        case .todo(let e): return .todo(updated(e))
        case .other(let kind, var base): change(&base); return .other(kind: kind, base)
        }
    }

    /// Lights, switches, and fans that are on.
    var isOn: Bool {
        switch self {
        case .light(let e): e.on
        case .switch(let e): e.on
        case .fan(let e): e.on
        default: false
        }
    }

    /// Lights and fans with a level, which get the slider templates.
    var hasLevel: Bool {
        switch self {
        case .light(let e): e.dimmable
        case .fan(let e): e.adjustable
        case .cover(let e): e.canSetPosition
        default: false
        }
    }
}

extension Device: Codable {
    private enum Key: String, CodingKey { case kind }

    init(from decoder: any Decoder) throws {
        let kind = try decoder.container(keyedBy: Key.self).decode(String.self, forKey: .kind)
        do {
            switch kind {
            case "light": self = .light(try Entity(from: decoder))
            case "switch": self = .switch(try Entity(from: decoder))
            case "fan": self = .fan(try Entity(from: decoder))
            case "thermostat": self = .thermostat(try Entity(from: decoder))
            case "lock": self = .lock(try Entity(from: decoder))
            case "cover": self = .cover(try Entity(from: decoder))
            case "binary_sensor": self = .binarySensor(try Entity(from: decoder))
            case "sensor": self = .sensor(try Entity(from: decoder))
            case "event": self = .event(try Entity(from: decoder))
            case "scene": self = .scene(try Entity(from: decoder))
            case "person": self = .person(try Entity(from: decoder))
            case "vacuum": self = .vacuum(try Entity(from: decoder))
            case "alarm": self = .alarm(try Entity(from: decoder))
            case "todo": self = .todo(try Entity(from: decoder))
            case "media_player": self = .mediaPlayer(try Entity(from: decoder))
            default: self = .other(kind: kind, try DeviceBase(from: decoder))
            }
        } catch {
            self = .other(kind: kind, try DeviceBase(from: decoder))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(kind, forKey: .kind)
        switch self {
        case .light(let e): try e.encode(to: encoder)
        case .switch(let e): try e.encode(to: encoder)
        case .fan(let e): try e.encode(to: encoder)
        case .thermostat(let e): try e.encode(to: encoder)
        case .lock(let e): try e.encode(to: encoder)
        case .cover(let e): try e.encode(to: encoder)
        case .binarySensor(let e): try e.encode(to: encoder)
        case .sensor(let e): try e.encode(to: encoder)
        case .event(let e): try e.encode(to: encoder)
        case .scene(let e): try e.encode(to: encoder)
        case .person(let e): try e.encode(to: encoder)
        case .vacuum(let e): try e.encode(to: encoder)
        case .alarm(let e): try e.encode(to: encoder)
        case .todo(let e): try e.encode(to: encoder)
        case .mediaPlayer(let e): try e.encode(to: encoder)
        case .other(_, let base): try base.encode(to: encoder)
        }
    }
}
