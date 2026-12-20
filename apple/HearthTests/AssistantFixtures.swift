@testable import Hearth

/// Devices and homes for Ask Hearth's tests.
enum AssistantFixtures {
    static func fan(_ id: String, _ name: String, room: String? = nil, homeKit: Bool = false, available: Bool = true) -> Device {
        .fan(Entity(base: DeviceBase(id: id, integrationId: homeKit ? "homekit" : "ha", name: name, room: room, available: available), state: Fan(on: true, adjustable: false, speed: 0)))
    }

    static func tile(_ link: String, label: String? = nil, twin: String? = nil) -> SavedTile {
        SavedTile(id: "tile-\(link)", kind: "fan", link: link, size: TileSize(1, 1), label: label, options: twin.map { ["twin": .string($0)] })
    }

    static func home(_ devices: [Device], tiles: [SavedTile] = [], twins: [String: String]? = nil) -> HomeSnapshot {
        HomeSnapshot(devices: devices, integrations: [], cameras: [], scenes: [], pages: [DashboardPage(id: "home", name: "Home", layout: tiles)], rooms: [], openMethod: "hold", twins: twins)
    }
}
