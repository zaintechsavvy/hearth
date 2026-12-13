import SwiftUI

/// The web grid's widths: eight columns wide, six under 1000 points, four under 700, and taller rows on a phone.
struct GridMetrics: Equatable {
    var columns: Int
    var gap: CGFloat
    var rowScale: CGFloat

    init(width: CGFloat) {
        columns = width > 1000 ? 8 : width > 700 ? 6 : 4
        gap = width > 700 ? Space.m : Space.s
        rowScale = width > 520 ? 1 : 1.22
    }
}

private struct GridCell: LayoutValueKey {
    static let defaultValue = Cell(column: 0, row: 0)
}

private struct GridSpan: LayoutValueKey {
    static let defaultValue = TileSize(1, 1)
}

private struct GridPage: LayoutValueKey {
    static let defaultValue = 0
}

/// Pages of `rows` rows, `width` wide and `stride` apart, set side by side for a dashboard that scrolls sideways.
struct GridPaging: Equatable {
    var rows: Int
    var width: CGFloat
    var stride: CGFloat
}

/// Square cells, as the web grid derives row height from column width; each tile sits at its cell for this width, and
/// with paging at its cell on its page.
struct GridLayout: Layout {
    var metrics: GridMetrics
    var paging: GridPaging?
    var pages = 1

    private func step(_ width: CGFloat) -> (column: CGFloat, row: CGFloat) {
        let column = (width - CGFloat(metrics.columns - 1) * metrics.gap) / CGFloat(metrics.columns)
        return (column, column * metrics.rowScale)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = paging?.width ?? proposal.width ?? 390
        let rows = subviews.map { $0[GridCell.self].row + $0[GridSpan.self].rows }.max() ?? 0
        let row = step(width).row
        let pages = CGFloat(max(pages - 1, subviews.map { $0[GridPage.self] }.max() ?? 0))
        return CGSize(width: width + pages * (paging?.stride ?? 0), height: CGFloat(rows) * row + CGFloat(max(0, rows - 1)) * metrics.gap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (column, row) = step(paging?.width ?? bounds.width)
        for subview in subviews {
            let cell = subview[GridCell.self], span = subview[GridSpan.self]
            let size = CGSize(width: CGFloat(span.columns) * column + CGFloat(span.columns - 1) * metrics.gap,
                              height: CGFloat(span.rows) * row + CGFloat(span.rows - 1) * metrics.gap)
            let page = CGFloat(subview[GridPage.self]) * (paging?.stride ?? 0)
            subview.place(at: CGPoint(x: bounds.minX + page + CGFloat(cell.column) * (column + metrics.gap), y: bounds.minY + CGFloat(cell.row) * (row + metrics.gap)),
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
    /// Set while editing: tiles wobble, drag to a new cell, and open their settings when tapped.
    var editor: DashboardEditor?
    /// A phone draws the arrangement `PhoneLayout` derives from the tiles' order, so a move there reorders them.
    var phone = false
    /// Set on a tablet: rows past a page's height go onto the pages to its right.
    var paging: GridPaging?
    @Binding var pages: Int
    /// Tiles whose Show when does not hold: left out and closed up, or dimmed and marked while editing.
    var hidden: Set<String> = []
    @State private var width: CGFloat = 0

    private var step: CGSize {
        let column = ((paging?.width ?? width) - CGFloat(metrics.columns - 1) * metrics.gap) / CGFloat(metrics.columns)
        return CGSize(width: column + metrics.gap, height: column * metrics.rowScale + metrics.gap)
    }

    private func span(_ tile: Tile) -> TileSize { phone ? PhoneLayout.span(tile) : tile.size }

    var body: some View {
        let all = phone ? PhoneLayout.tiles(tiles) : tiles
        let gone = editor == nil ? hidden : []
        let shown = gone.isEmpty ? all : all.filter { !gone.contains($0.id) }
        let spans = Dictionary(uniqueKeysWithValues: all.map { ($0.id, span($0)) })
        let origin = placed && !phone
            ? Placement.collapse(Placement.arrange(all, columns: metrics.columns, placed: true, span: span), spans: spans, columns: metrics.columns, hidden: gone)
            : Placement.arrange(shown, columns: metrics.columns, placed: false, span: span)
        let cells = editor?.preview ?? origin
        let settling = editor?.settling ?? [:]
        let filled = paging.map { Placement.pages(origin, spans: spans, rows: $0.rows) } ?? [0]
        let starts = paging.map { paging in (0..<max(filled.count + (editor?.dragging == nil ? 0 : 1), editor?.pages ?? 0)).map { Placement.start($0, of: filled, rows: paging.rows) } } ?? [0]
        let page = { (cell: Cell) in starts.lastIndex { $0 <= cell.row } ?? 0 }
        let local = { (cell: Cell) in Cell(column: cell.column, row: cell.row - starts[page(cell)]) }
        let frame = paging.flatMap { editor == nil ? nil : PageFrame(starts: filled, rows: $0.rows, stride: $0.stride) }
        GlassEffectContainer(spacing: 0) {
            GridLayout(metrics: metrics, paging: paging, pages: starts.count) {
                if let id = editor?.dragging, let tile = shown.first(where: { $0.id == id }), let landing = cells[id] {
                    Tiles.shape
                        .strokeBorder(Color.primary.opacity(0.2), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))
                        .layoutValue(key: GridCell.self, value: local(landing))
                        .layoutValue(key: GridPage.self, value: page(landing))
                        .layoutValue(key: GridSpan.self, value: Placement.within(span(tile), metrics.columns))
                        .transition(.opacity)
                }
                ForEach(shown) { tile in
                    let at = (editor?.dragging == tile.id ? origin[tile.id] : cells[tile.id]) ?? Cell(column: 0, row: 0)
                    GridTile(tile: tile, editor: editor, step: step, columns: metrics.columns, cells: origin, spans: spans, phone: phone, paging: frame, content: TileView(tile: tile, snapshot: snapshot))
                        .equatable()
                        .layoutValue(key: GridCell.self, value: local(at))
                        .layoutValue(key: GridPage.self, value: page(at))
                        .layoutValue(key: GridSpan.self, value: Placement.within(span(tile), metrics.columns))
                        .opacity(editor != nil && hidden.contains(tile.id) && editor?.dragging != tile.id ? 0.45 : 1)
                        .zIndex(editor?.dragging == tile.id ? 1000 : settling[tile.id] ?? 0)
                        .transition(.opacity)
                }
            }
            .scrollTargetLayout()
        }
        .overlay {
            if let editor {
                GridLayout(metrics: metrics, paging: paging, pages: starts.count) {
                    ForEach(shown) { tile in
                        let at = cells[tile.id] ?? Cell(column: 0, row: 0)
                        TileCorner(tile: tile, editor: editor)
                            .overlay(alignment: .bottomLeading) { if hidden.contains(tile.id), editor.dragging != tile.id { HiddenNowMark() } }
                            .layoutValue(key: GridCell.self, value: local(at))
                            .layoutValue(key: GridPage.self, value: page(at))
                            .layoutValue(key: GridSpan.self, value: Placement.within(span(tile), metrics.columns))
                    }
                }
            }
        }
        .environment(\.tilesEditing, editor != nil)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .animation(Tiles.spring, value: tiles)
        .animation(Tiles.spring, value: editor?.preview)
        .animation(Tiles.spring, value: metrics)
        .onChange(of: starts.count, initial: true) { _, count in pages = count }
    }
}

/// A tile drawn from only what it shows, so a change elsewhere in the home leaves its body alone.
struct TileView: View, Equatable {
    let tile: Tile
    let device: Device?
    let scene: HearthScene?
    let camera: CameraSource?
    let pinOpens: Bool
    @Environment(\.tileNamespace) private var namespace

    init(tile: Tile, snapshot: HomeSnapshot) {
        self.tile = tile
        device = snapshot.device(tile.link)
        scene = tile.link.flatMap { link in snapshot.scenes.first { "scene:\($0.id)" == link } }
        camera = tile.kind == "camera" ? CameraSource(tile: tile.link, label: tile.label, in: snapshot) : nil
        pinOpens = snapshot.openMethod == "pin"
    }

    static func == (a: TileView, b: TileView) -> Bool {
        a.tile == b.tile && a.device == b.device && a.scene == b.scene && a.camera == b.camera && a.pinOpens == b.pinOpens
    }

    var body: some View {
        content.zoomSource(tile.id, namespace)
    }

    @ViewBuilder private var content: some View {
        if tile.kind == "activity" {
            ActivityTile(tile: tile)
        } else if EverydayTile.kinds.contains(tile.kind) {
            EverydayTile(tile: tile)
        } else if HouseholdTile.kinds.contains(tile.kind) {
            HouseholdTile(tile: tile)
        } else if GadgetTile.handles(tile, device) {
            GadgetTile(tile: tile, device: device)
        } else if tile.kind == "camera" {
            CameraTile(tile: tile, source: camera, device: device)
        } else if tile.link?.hasPrefix("scene:") == true {
            if let scene { SceneTile(tile: tile, scene: scene) } else { PlaceholderTile(tile: tile, device: nil) }
        } else if let device {
            switch device {
            case .light, .switch, .fan: ToggleTile(tile: tile, device: device)
            case .thermostat(let thermostat): ThermostatTile(tile: tile, device: thermostat)
            case .event(let event) where event.eventClass == "doorbell": DoorbellTile(tile: tile, doorbell: event)
            case .lock, .cover, .binarySensor, .sensor, .event, .scene: StateTile(tile: tile, device: device, pinOpens: pinOpens)
            case .mediaPlayer(let player): MusicTile(tile: tile, player: player)
            case .other, .person, .vacuum, .alarm, .todo: PlaceholderTile(tile: tile, device: device)
            }
        } else {
            PlaceholderTile(tile: tile, device: nil)
        }
    }
}

/// Marks a tile, while editing, whose Show when does not hold right now.
private struct HiddenNowMark: View {
    var body: some View {
        Label("Hidden now", systemImage: "eye.slash")
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .glassEffect(.regular, in: .capsule)
            .padding(8)
            .allowsHitTesting(false)
    }
}
