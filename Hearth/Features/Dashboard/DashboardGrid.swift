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
    /// Set while editing: tiles wobble, drag to a new cell, and open their settings when tapped.
    var editor: DashboardEditor?
    /// A phone draws the arrangement `PhoneLayout` derives from the tiles' order, so a move there reorders them.
    var phone = false
    /// Tiles whose Show when does not hold: left out and closed up, or dimmed and marked while editing.
    var hidden: Set<String> = []
    @State private var width: CGFloat = 0

    private var step: CGSize {
        let column = (width - CGFloat(metrics.columns - 1) * metrics.gap) / CGFloat(metrics.columns)
        return CGSize(width: column + metrics.gap, height: column * metrics.rowScale + metrics.gap)
    }

    private func span(_ tile: Tile) -> TileSize { phone ? PhoneLayout.span(tile) : tile.size }

    var body: some View {
        let all = phone ? PhoneLayout.tiles(tiles) : tiles
        let gone = editor == nil ? hidden : []
        let shown = gone.isEmpty ? all : all.filter { !gone.contains($0.id) }
        let spans = Dictionary(uniqueKeysWithValues: all.map { ($0.id, span($0)) })
        let origin = placed && !phone
            ? Placement.collapse(Placement.arrange(all, columns: metrics.columns, placed: true, yielding: hidden, span: span), spans: spans, columns: metrics.columns, hidden: gone)
            : Placement.arrange(shown, columns: metrics.columns, placed: false, span: span)
        let cells = editor?.preview ?? origin
        let settling = editor?.settling ?? [:]
        GlassEffectContainer(spacing: 0) {
            GridLayout(metrics: metrics) {
                if let id = editor?.dragging, let tile = shown.first(where: { $0.id == id }), let landing = cells[id] {
                    Tiles.shape
                        .strokeBorder(Color.primary.opacity(0.2), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))
                        .layoutValue(key: GridCell.self, value: landing)
                        .layoutValue(key: GridSpan.self, value: Placement.within(span(tile), metrics.columns))
                        .transition(.opacity)
                }
                ForEach(shown) { tile in
                    let at = (editor?.dragging == tile.id ? origin[tile.id] : cells[tile.id]) ?? Cell(column: 0, row: 0)
                    GridTile(tile: tile, editor: editor, step: step, columns: metrics.columns, cells: origin, spans: spans, phone: phone, content: TileView(tile: tile, snapshot: snapshot))
                        .equatable()
                        .layoutValue(key: GridCell.self, value: at)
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
                GridLayout(metrics: metrics) {
                    ForEach(shown) { tile in
                        let at = cells[tile.id] ?? Cell(column: 0, row: 0)
                        TileCorner(tile: tile, editor: editor)
                            .overlay(alignment: .bottomLeading) { if hidden.contains(tile.id), editor.dragging != tile.id { HiddenNowMark() } }
                            .layoutValue(key: GridCell.self, value: at)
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
        device = snapshot.device(tile.link).map { $0.unknown ? $0.placeholder : $0 }
        scene = tile.link.flatMap { link in snapshot.scenes.first { "scene:\($0.id)" == link } }
        camera = tile.kind == "camera" ? CameraSource(tile: tile.link, label: tile.label, in: snapshot) : nil
        pinOpens = snapshot.openMethod == "pin"
    }

    static func == (a: TileView, b: TileView) -> Bool {
        a.tile == b.tile && a.device == b.device && a.scene == b.scene && a.camera == b.camera && a.pinOpens == b.pinOpens
    }

    /// A tile whose device is unknown shows `Device.placeholder` and does nothing when touched until the device reports.
    var body: some View {
        let unknown = device?.unknown == true
        content.zoomSource(tile.id, device?.kind == "thermostat" ? nil : namespace)
            .task(id: device?.isHomeKit == true ? device?.id : nil) { if let id = device?.id, device?.isHomeKit == true { HomeKitDevices.shared.refresh(id) } }
            .overlay {
                if device?.available == false {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                        .allowsHitTesting(false)
                }
            }
            .environment(\.tileUnknown, unknown)
            .allowsHitTesting(!unknown)
            .disabled(unknown)
    }

    @ViewBuilder private var content: some View {
        if let slot = tile.slot {
            SlotTile(tile: tile, kind: slot)
        } else if tile.kind == "activity" {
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
        } else if HomeKitDevices.id(tile.link) != nil {
            HomeKitDeviceAwayTile(tile: tile)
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
