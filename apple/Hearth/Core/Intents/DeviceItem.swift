import AppIntents
import CoreSpotlight

/// A device Siri, Shortcuts, Spotlight, widgets and controls can name: anything Hearth can switch, lock, open or set.
struct DeviceItem: AppEntity, IndexedEntity, Hashable {
    enum Filter: Sendable {
        case any, power, light, lock, garage, thermostat, speaker

        func matches(_ device: Device) -> Bool {
            switch (self, device) {
            case (.any, .light), (.any, .switch), (.any, .fan), (.any, .lock), (.any, .cover), (.any, .thermostat): true
            case (.power, .light), (.power, .switch), (.power, .fan): true
            case (.light, .light(let e)): e.dimmable
            case (.lock, .lock): true
            case (.garage, .cover(let e)): ["garage", "door", "gate"].contains(e.coverClass)
            case (.thermostat, .thermostat): true
            case (.speaker, .mediaPlayer(let e)): e.auxiliary != true
            default: false
            }
        }
    }

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Device", numericFormat: "\(placeholder: .int) devices")
    static let defaultQuery = DeviceQuery()

    let id: String
    let name: String
    let room: String?
    let symbol: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: room.map { "\($0)" }, image: .init(systemName: symbol))
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        attributes.keywords = [room, "Hearth"].compactMap { $0 }
        return attributes
    }

    static func all(_ filter: Filter) async throws -> [DeviceItem] {
        try await HomeService.snapshot(cached: true).devices.filter { $0.available && filter.matches($0) }.map(DeviceItem.init)
    }
}

extension DeviceItem {
    init(_ device: Device) {
        self.init(id: device.id, name: device.name, room: device.room, symbol: TileIcons.symbol(TileIcons.defaultStyle(device).icon))
    }
}

struct DeviceQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [DeviceItem] {
        try await HomeService.snapshot(cached: true).devices.filter { identifiers.contains($0.id) }.map(DeviceItem.init)
    }

    func entities(matching string: String) async throws -> [DeviceItem] {
        try await DeviceItem.all(.any).filter { $0.name.localizedStandardContains(string) || ($0.room?.localizedStandardContains(string) ?? false) }
    }

    func suggestedEntities() async throws -> [DeviceItem] { try await DeviceItem.all(.any) }
}

struct PowerOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] { try await DeviceItem.all(.power) }
}

struct DimmableOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] { try await DeviceItem.all(.light) }
}

struct LockOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] { try await DeviceItem.all(.lock) }
}

struct GarageOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] { try await DeviceItem.all(.garage) }
}

struct SpeakerOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] { try await DeviceItem.all(.speaker) }
}

struct ThermostatOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] { try await DeviceItem.all(.thermostat) }
}
