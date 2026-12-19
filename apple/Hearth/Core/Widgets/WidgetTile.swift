import Foundation
import WidgetKit

/// A device or scene as a widget draws it, with the action a tap runs.
struct WidgetTile: Hashable, Identifiable, Sendable {
    enum Style: Hashable, Sendable {
        case toggle, scene
        case access(since: Date?)
        case thermostat(ClimateReading)
    }

    enum Action: Hashable, Sendable {
        case device(DeviceItem, DeviceCommand, sensitive: Bool)
        case scene(SceneItem)
        case none
    }

    var id: String
    var name: String
    var symbol: String
    var state: String
    var active: Bool
    var color: String?
    var level: Double?
    var style: Style
    var action: Action
    var armedUntil: Date?

    init?(_ device: Device, color: String? = nil) {
        let look = TileIcons.defaultStyle(device)
        id = device.id
        name = device.name
        symbol = TileIcons.stateSymbol(device, icon: look.icon)
        state = device.state.text
        active = device.state.active
        self.color = color ?? look.color
        action = .none
        switch device {
        case .thermostat(let e):
            style = .thermostat(ClimateReading(e))
            return
        case .scene:
            style = .scene
            if device.available { action = .scene(SceneItem(id: device.id, name: device.name, symbol: symbol)) }
            return
        case .lock:
            style = .access(since: device.changedDate)
            symbol = active ? "lock.open.fill" : "lock.fill"
        case .cover(let e) where ["garage", "door", "gate"].contains(e.coverClass):
            style = .access(since: device.changedDate)
        case .light, .switch, .fan, .cover:
            style = .toggle
            level = device.hasLevel ? device.level : nil
        default:
            return nil
        }
        guard device.available, let command = device.tapCommand else { return }
        let sensitive = device.isSensitive(command)
        action = .device(DeviceItem(device), command, sensitive: sensitive)
        if sensitive { armedUntil = ArmedAction.expiry(device.id, .init(command)) }
    }

    init(_ scene: HearthScene) {
        let item = SceneItem(id: "scene:\(scene.id)", name: scene.name, symbol: TileIcons.symbol(scene.icon ?? "sparkles"))
        id = item.id
        name = scene.name
        symbol = item.symbol
        state = "Run"
        active = false
        color = scene.color ?? HearthScene.defaultColor
        style = .scene
        action = .scene(item)
    }

    var command: DeviceCommand? { if case .device(_, let command, _) = action { command } else { nil } }

    /// How many tiles a widget shows, and how many it shows from the dashboard when none are chosen.
    static func capacity(_ family: WidgetFamily) -> (most: Int, unchosen: Int) {
        switch family {
        case .systemSmall: (4, 2)
        case .systemMedium: (6, 4)
        case .systemLarge, .systemExtraLarge: (8, 8)
        case .accessoryRectangular: (2, 1)
        default: (1, 1)
        }
    }

    /// The chosen devices and scenes in order, or else the first page's tiles that a widget can show, as laid out.
    static func tiles(_ snapshot: HomeSnapshot, chosen: [String] = [], family: WidgetFamily) -> [WidgetTile] {
        func tile(_ link: String, color: String? = nil) -> WidgetTile? {
            if link.hasPrefix("scene:") { return snapshot.scenes.first { "scene:\($0.id)" == link }.map(WidgetTile.init) }
            return snapshot.device(link).flatMap { WidgetTile($0, color: color) }
        }
        let capacity = capacity(family)
        if !chosen.isEmpty { return Array(chosen.compactMap { tile($0) }.prefix(capacity.most)) }
        let saved = snapshot.pages.first?.layout.filter { $0.hidden != true } ?? []
        return Array(saved.compactMap { saved in saved.link.flatMap { tile($0, color: saved.color) } }.prefix(capacity.unchosen))
    }

    /// With every second-tap window lapsed by `date`.
    static func lapsed(_ tiles: [WidgetTile], at date: Date) -> [WidgetTile] {
        tiles.map { tile in
            var tile = tile
            if let until = tile.armedUntil, until <= date { tile.armedUntil = nil }
            return tile
        }
    }
}
