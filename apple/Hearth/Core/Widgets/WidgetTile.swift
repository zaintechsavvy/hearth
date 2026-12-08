import WidgetKit

/// A device or scene as a widget draws it, with the action a tap runs.
struct WidgetTile: Hashable, Identifiable, Sendable {
    enum Action: Hashable, Sendable {
        case device(DeviceItem, DeviceActionIntent.Action)
        case scene(SceneItem)
        case none
    }

    var id: String
    var name: String
    var symbol: String
    var state: String
    var active: Bool
    var color: String?
    var action: Action

    init(_ device: Device, color: String? = nil) {
        let style = TileIcons.defaultStyle(device)
        id = device.id
        name = device.name
        symbol = TileIcons.stateSymbol(device, icon: style.icon)
        state = device.state.text
        active = device.state.active
        self.color = color ?? style.color
        action = device.available ? device.tapCommand.map { .device(DeviceItem(device), DeviceActionIntent.Action($0)) } ?? .none : .none
    }

    init(_ scene: HearthScene) {
        let item = SceneItem(id: "scene:\(scene.id)", name: scene.name, symbol: TileIcons.symbol(scene.icon ?? "sparkles"))
        id = item.id
        name = scene.name
        symbol = item.symbol
        state = "Run"
        active = false
        color = "violet"
        action = .scene(item)
    }

    /// The chosen devices and scenes, or else the first page's tiles that do something when tapped, in the order laid out.
    static func favourites(_ snapshot: HomeSnapshot, chosen: [String] = []) -> [WidgetTile] {
        func tile(_ link: String, color: String? = nil) -> WidgetTile? {
            if link.hasPrefix("scene:") { return snapshot.scenes.first { "scene:\($0.id)" == link }.map(WidgetTile.init) }
            guard let device = snapshot.device(link), device.tapCommand != nil else { return nil }
            return WidgetTile(device, color: color)
        }
        if !chosen.isEmpty { return chosen.compactMap { tile($0) } }
        let saved = snapshot.pages.first?.layout.filter { $0.hidden != true } ?? []
        return saved.compactMap { saved in saved.link.flatMap { tile($0, color: saved.color) } }
    }
}

/// What a home widget shows: its tiles, or why it has none.
struct HomeWidgetEntry: TimelineEntry, Sendable {
    var date: Date
    var tiles: [WidgetTile]
    var message: String?

    static let signedOut = HomeWidgetEntry(date: Date(), tiles: [], message: "Open Hearth to sign in.")
}
