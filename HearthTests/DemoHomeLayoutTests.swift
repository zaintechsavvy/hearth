import XCTest
@testable import Hearth

/// The demo home is what the screenshots and the launch video show, so every page and room fills at least a screen
/// without a hole and shows each device once, on an iPhone's four columns and an iPad's eight. The cells follow
/// `DashboardGrid`; a screen is six rows on an iPhone and nine on a 13-inch iPad held upright.
@MainActor
final class DemoHomeLayoutTests: XCTestCase {
    private let snapshot = DemoHome().snapshot

    private struct View {
        var name: String
        var tiles: [Tile]
        var placed: Bool
    }

    private func views(_ screen: String) -> [View] {
        let pages = snapshot.pages.map { page in
            View(name: page.name, tiles: DashboardLayout.resolve(page.layout, devices: snapshot.devices), placed: true)
        }
        let rooms = Place.all(snapshot, screen: screen, open: nil).filter { $0.kind == .room }.map { room in
            View(name: room.name, tiles: Place.tiles(in: room.id, snapshot, screen: screen).map(\.tile), placed: false)
        }
        return pages + rooms
    }

    private func cells(_ view: View, screen: String) -> (cells: [String: Cell], spans: [String: TileSize], columns: Int) {
        let phone = screen == "phone", columns = phone ? 4 : 8
        let all = phone ? PhoneLayout.tiles(view.tiles) : view.tiles
        let hidden = TileConditions.hidden(all, in: snapshot, screen: screen)
        let shown = all.filter { !hidden.contains($0.id) }
        let span = { (tile: Tile) in Placement.within(phone ? PhoneLayout.span(tile) : tile.size, columns) }
        let spans = Dictionary(uniqueKeysWithValues: shown.map { ($0.id, span($0)) })
        let placed = view.placed && !phone
            ? Placement.collapse(Placement.arrange(all, columns: columns, placed: true, yielding: hidden, span: span), spans: Dictionary(uniqueKeysWithValues: all.map { ($0.id, span($0)) }), columns: columns, hidden: hidden)
            : Placement.arrange(shown, columns: columns, placed: false, span: span)
        return (placed.filter { spans[$0.key] != nil }, spans, columns)
    }

    private func picture(_ cells: [String: Cell], _ spans: [String: TileSize], columns: Int) -> (text: String, holes: Int) {
        let rows = cells.map { $0.value.row + spans[$0.key]!.rows }.max() ?? 0
        var grid = Array(repeating: Array(repeating: ".", count: columns), count: rows)
        for (index, (id, cell)) in cells.sorted(by: { Placement.order($0.value, $1.value) }).enumerated() {
            let mark = String(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")[index % 52])
            for row in cell.row..<(cell.row + spans[id]!.rows) {
                for column in cell.column..<(cell.column + spans[id]!.columns) { grid[row][column] = mark }
            }
        }
        return (grid.map { $0.joined() }.joined(separator: "\n"), grid.joined().filter { $0 == "." }.count)
    }

    func testEveryPageAndRoomFillsAScreenWithoutHoles() {
        for (screen, screenful) in [("phone", 6), ("tablet", 9)] {
            for view in views(screen) {
                let (cells, spans, columns) = cells(view, screen: screen)
                let (text, holes) = picture(cells, spans, columns: columns)
                XCTAssertEqual(holes, 0, "\(view.name) on \(screen) has holes:\n\(text)")
                XCTAssertGreaterThanOrEqual(text.split(separator: "\n").count, screenful, "\(view.name) on \(screen) is short:\n\(text)")
            }
        }
    }

    func testEachDeviceShowsOncePerPageAndRoom() {
        for screen in ["phone", "tablet", "wall"] {
            for view in views(screen) {
                let links = view.tiles.filter { TileConditions.shown($0.when, in: snapshot, screen: screen) }.compactMap(\.link)
                let twice = Dictionary(links.map { ($0, 1) }, uniquingKeysWith: +).filter { $0.value > 1 }.keys.sorted()
                XCTAssertEqual(twice, [], "\(view.name) on \(screen) repeats \(twice)")
            }
        }
    }

    func testOneMusicTilePerPage() {
        for screen in ["phone", "tablet"] {
            for page in snapshot.pages {
                let music = DashboardLayout.resolve(page.layout, devices: snapshot.devices).filter { $0.kind == "media_player" && TileConditions.shown($0.when, in: snapshot, screen: screen) }
                XCTAssertLessThanOrEqual(music.count, 1, "\(page.name) on \(screen)")
            }
        }
    }
}
