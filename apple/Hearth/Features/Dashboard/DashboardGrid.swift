import SwiftUI

/// The web grid's widths: eight columns wide, six under 1000 points, four under 700, and taller rows on a phone.
struct GridMetrics: Equatable {
    var columns: Int
    var gap: CGFloat
    var rowScale: CGFloat

    init(width: CGFloat) {
        columns = width > 1000 ? 8 : width > 700 ? 6 : 4
        gap = width > 700 ? 16 : width > 520 ? 12 : 10
        rowScale = width > 520 ? 1 : 1.22
    }
}

private struct GridCell: LayoutValueKey {
    static let defaultValue = Cell(column: 0, row: 0)
}

private struct GridSpan: LayoutValueKey {
    static let defaultValue = TileSize(1, 1)
}

/// Square cells, as the web grid derives row height from column width; each tile sits at its cell for this width.
struct GridLayout: Layout {
    var metrics: GridMetrics

    private func step(_ width: CGFloat) -> (column: CGFloat, row: CGFloat) {
        let column = (width - CGFloat(metrics.columns - 1) * metrics.gap) / CGFloat(metrics.columns)
        return (column, column * metrics.rowScale)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 390
        let rows = subviews.map { $0[GridCell.self].row + $0[GridSpan.self].rows }.max() ?? 0
        let row = step(width).row
        return CGSize(width: width, height: CGFloat(rows) * row + CGFloat(max(0, rows - 1)) * metrics.gap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (column, row) = step(bounds.width)
        for subview in subviews {
            let cell = subview[GridCell.self], span = subview[GridSpan.self]
            let size = CGSize(width: CGFloat(span.columns) * column + CGFloat(span.columns - 1) * metrics.gap,
                              height: CGFloat(span.rows) * row + CGFloat(span.rows - 1) * metrics.gap)
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(cell.column) * (column + metrics.gap), y: bounds.minY + CGFloat(cell.row) * (row + metrics.gap)),
                          proposal: ProposedViewSize(size))
        }
    }
}

struct DashboardGrid: View {
    let tiles: [Tile]
    let snapshot: HomeSnapshot
    let metrics: GridMetrics
    /// Off for a room, which packs what it shows from the top instead of keeping each tile's place.
    var placed = true

    var body: some View {
        let cells = Placement.arrange(tiles, columns: metrics.columns, placed: placed)
        GridLayout(metrics: metrics) {
            ForEach(tiles) { tile in
                TileView(tile: tile, snapshot: snapshot)
                    .layoutValue(key: GridCell.self, value: cells[tile.id] ?? Cell(column: 0, row: 0))
                    .layoutValue(key: GridSpan.self, value: Placement.within(tile.size, metrics.columns))
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(Tiles.spring, value: tiles.map(\.id))
        .animation(Tiles.spring, value: metrics)
    }
}

struct TileView: View {
    let tile: Tile
    let snapshot: HomeSnapshot
    @Environment(\.tileNamespace) private var namespace

    var body: some View {
        content.zoomSource(tile.id, namespace)
    }

    @ViewBuilder private var content: some View {
        let device = snapshot.device(tile.link)
        if tile.kind == "activity" {
            ActivityTile(tile: tile)
        } else if EverydayTile.kinds.contains(tile.kind) {
            EverydayTile(tile: tile)
        } else if HouseholdTile.kinds.contains(tile.kind) {
            HouseholdTile(tile: tile)
        } else if GadgetTile.handles(tile, device) {
            GadgetTile(tile: tile, device: device)
        } else if let link = tile.link, link.hasPrefix("scene:") {
            if let scene = snapshot.scenes.first(where: { "scene:\($0.id)" == link }) { SceneTile(tile: tile, scene: scene) } else { PlaceholderTile(tile: tile, device: nil) }
        } else if let device {
            switch device {
            case .light, .switch, .fan: ToggleTile(tile: tile, device: device)
            case .thermostat(let thermostat): ThermostatTile(tile: tile, device: thermostat)
            case .lock, .cover, .binarySensor, .sensor, .event, .scene: StateTile(tile: tile, device: device)
            case .other, .person, .vacuum, .alarm, .todo: PlaceholderTile(tile: tile, device: device)
            }
        } else {
            PlaceholderTile(tile: tile, device: nil)
        }
    }
}
