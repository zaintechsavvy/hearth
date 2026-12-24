import Foundation

/// Somewhere the dashboard can show: a saved page, laid out by hand, or a room, which gathers the tiles of its devices
/// from every page. Pages keep their ids in `@AppStorage("page")`; the room shown is `homeRoom`, nil while on a page.
struct Place: Hashable, Identifiable {
    enum Kind: Hashable { case page, room }

    let kind: Kind
    /// A page's id, or a room's name.
    let id: String
    let name: String

    static func page(_ page: DashboardPage) -> Place { Place(kind: .page, id: page.id, name: page.name) }
    static func room(_ room: String) -> Place { Place(kind: .room, id: room, name: room) }

    static func == (lhs: Place, rhs: Place) -> Bool { lhs.kind == rhs.kind && lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(kind); hasher.combine(id) }

    var identifier: String { "place-\(kind == .page ? "page" : "room")-\(id)" }

    /// Every page, then the rooms in the home's order: those with a tile on this kind of screen, those with no devices yet,
    /// which someone made to fill, and the one open. A room whose devices have no tiles has nothing to show, so it stays out.
    /// A tiled device's room missing from the home's list, as an Apple Home room can be, follows in the order first tiled.
    static func all(_ snapshot: HomeSnapshot, screen: String, open room: String?) -> [Place] {
        let rooms = rooms(snapshot)
        let tiledInOrder = snapshot.pages.flatMap { tiles(on: $0, snapshot, screen: screen) }.compactMap { $0.link.flatMap { rooms[$0] } }
        let tiled = Set(tiledInOrder), furnished = Set(rooms.values)
        return snapshot.pages.map(Place.page) + (snapshot.rooms.filter { tiled.contains($0) || !furnished.contains($0) || $0 == room } + unlisted(tiledInOrder, snapshot)).map(Place.room)
    }

    /// The rooms named here that the home's list leaves out, each once in the order first named.
    static func unlisted(_ rooms: [String], _ snapshot: HomeSnapshot) -> [String] {
        var listed = Set(snapshot.rooms)
        return rooms.filter { listed.insert($0).inserted }
    }

    /// A room's tiles from every page in order, each device once, with the page each came from.
    static func tiles(in room: String, _ snapshot: HomeSnapshot, screen: String) -> [(tile: Tile, page: String)] {
        let rooms = rooms(snapshot)
        var devices = Set<String>(), ids = Set<String>()
        return snapshot.pages.flatMap { page in
            tiles(on: page, snapshot, screen: screen).compactMap { tile in
                guard let link = tile.link, rooms[link] == room, devices.insert(link).inserted, ids.insert(tile.id).inserted else { return nil }
                return (tile, page.id)
            }
        }
    }

    /// The page holding most of a room's tiles, the first on a tie, which editing a room opens.
    static func source(of room: String, _ snapshot: HomeSnapshot, screen: String) -> String? {
        let counts = Dictionary(tiles(in: room, snapshot, screen: screen).map { ($0.page, 1) }, uniquingKeysWith: +)
        return snapshot.pages.map(\.id).max { counts[$0, default: 0] < counts[$1, default: 0] }.flatMap { counts[$0] == nil ? nil : $0 }
    }

    private static func rooms(_ snapshot: HomeSnapshot) -> [String: String] {
        Dictionary(snapshot.devices.compactMap { device in device.room.map { (device.id, $0) } }, uniquingKeysWith: { first, _ in first })
    }

    private static func tiles(on page: DashboardPage, _ snapshot: HomeSnapshot, screen: String) -> [Tile] {
        DashboardLayout.resolve(page.layout, devices: snapshot.devices).filter { $0.when?.screen.map { $0 == screen } ?? true }
    }
}
