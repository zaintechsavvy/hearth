import SwiftUI

/// A tablet's pages as a drag sees them: the first row of each page the layout fills, how many rows a page holds, and
/// how far apart the pages sit.
struct PageFrame: Equatable {
    var starts: [Int]
    var rows: Int
    var stride: CGFloat
}

/// One page being edited: its tiles as they will be saved, the drag in progress, and the last layout to undo to.
@MainActor
@Observable
final class DashboardEditor {
    enum Sheet: Identifiable {
        case tile(String), add, templates

        var id: String {
            switch self {
            case .tile(let id): "tile:\(id)"
            case .add: "add"
            case .templates: "templates"
            }
        }
    }

    struct Undo {
        var label: String
        var tiles: [Tile]
    }

    let store: HomeStore
    let pageId: String
    private(set) var tiles: [Tile]
    private(set) var preview: [String: Cell]?
    private(set) var dragging: String?
    /// Tiles still flying to new cells, by how far they go, so the furthest is drawn above the rest.
    private(set) var settling: [String: Double] = [:]
    var dragOffset: CGSize = .zero
    /// The tablet page showing, which a drag held at the screen's edge turns.
    var page = 0
    /// The most pages a drag has turned through, so an empty page opened past the last stays until editing ends.
    private(set) var pages = 0
    var sheet: Sheet?
    /// The tile just added, which the dashboard scrolls to and outlines for a moment.
    var added: String?
    /// The tiles picked in select mode, or nil outside it.
    var selected: Set<String>?
    private(set) var undo: Undo?
    private(set) var error: String?

    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var undoTimer: Task<Void, Never>?

    init(store: HomeStore, pageId: String, tiles: [Tile]) {
        self.store = store
        self.pageId = pageId
        self.tiles = tiles
    }

    func tile(_ id: String) -> Tile? { tiles.first { $0.id == id } }

    // MARK: Changes

    func remove(_ id: String, undoable: Bool = false) {
        if undoable { offerUndo("Tile removed") }
        tiles.removeAll { $0.id == id }
        save()
    }

    func toggleSelected(_ id: String) {
        guard var picked = selected else { return }
        if picked.remove(id) == nil { picked.insert(id) }
        selected = picked
    }

    func removeSelected() {
        guard let picked = selected, !picked.isEmpty else { return }
        offerUndo(picked.count == 1 ? "Tile removed" : "\(picked.count) tiles removed")
        tiles.removeAll { picked.contains($0.id) }
        selected = nil
        save()
    }

    func style(_ id: String, label: String? = nil, icon: String? = nil, color: String? = nil) {
        update(id) { tile in
            if let label { tile.label = label.trimmingCharacters(in: .whitespaces).isEmpty ? nil : label }
            if let icon { tile.icon = icon }
            if let color { tile.color = color }
        }
    }

    /// On a phone the pick is the tile's phone template; elsewhere it is the size every other screen shares.
    func resize(_ id: String, to option: SizeOption, phone: Bool) {
        update(id) {
            if phone { return $0.phone = PhoneTemplate(size: option.size, variant: option.variant) }
            $0.size = option.size
            $0.options["variant"] = option.variant.map(JSONValue.string)
        }
    }

    func setOption(_ id: String, _ key: String, _ on: Bool) {
        update(id) { $0.options[key] = on ? .bool(true) : nil }
    }

    func setValue(_ id: String, _ key: String, _ value: JSONValue?) {
        update(id) { $0.options[key] = value }
    }

    func setWhen(_ id: String, _ when: TileWhen?) {
        update(id) { $0.when = when?.device == nil && when?.screen == nil ? nil : when }
    }

    func relink(_ id: String, to link: String) {
        update(id) { $0.link = link }
    }

    func add(_ tile: Tile) {
        tiles.append(tile)
        added = tile.id
        save()
    }

    func replace(with next: [Tile], label: String) {
        offerUndo(label)
        tiles = next
        save()
    }

    func restore() {
        guard let undo else { return }
        tiles = undo.tiles
        self.undo = nil
        save()
    }

    private func update(_ id: String, _ change: (inout Tile) -> Void) {
        guard let index = tiles.firstIndex(where: { $0.id == id }) else { return }
        change(&tiles[index])
        save()
    }

    private func offerUndo(_ label: String) {
        undo = Undo(label: label, tiles: tiles)
        undoTimer?.cancel()
        undoTimer = Task {
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            undo = nil
        }
    }

    // MARK: Dragging

    @ObservationIgnored private var origin: [String: Cell]?

    @ObservationIgnored private var target: Cell?
    @ObservationIgnored private var replan: Task<Void, Never>?
    @ObservationIgnored private var plan: (() -> [String: Cell])?
    @ObservationIgnored private var settled: Task<Void, Never>?
    @ObservationIgnored private var startPage = 0
    @ObservationIgnored private var edge = 0
    @ObservationIgnored private var turning: Task<Void, Never>?
    @ObservationIgnored private var last: (offset: CGSize, x: CGFloat, step: CGSize, cells: [String: Cell], spans: [String: TileSize], columns: Int, paging: PageFrame)?

    /// Follows the finger, and moves the other tiles only once the cell under it has held for a moment, so passing over
    /// tiles on the way does not shuffle them. On a tablet's pages the cell is on the page showing, and holding the tile
    /// at the screen's edge turns to the page beside it, or to a new empty page past the last.
    func drag(_ id: String, offset: CGSize, at x: CGFloat, step: CGSize, cells: [String: Cell], spans: [String: TileSize], columns: Int, paging: PageFrame?) {
        if origin == nil { startPage = page }
        let start = origin ?? cells
        guard let from = start[id] else { return }
        origin = start
        dragging = id
        let column = from.column + Int((offset.width / step.width).rounded())
        var cell = Cell(column: column, row: max(0, from.row + Int((offset.height / step.height).rounded())))
        if let paging {
            last = (offset, x, step, cells, spans, columns, paging)
            dragOffset = CGSize(width: offset.width + CGFloat(page - startPage) * paging.stride, height: offset.height)
            let home = paging.starts.lastIndex { $0 <= from.row } ?? 0
            let top = Placement.start(page, of: paging.starts, rows: paging.rows)
            let height = Placement.start(page + 1, of: paging.starts, rows: paging.rows) - top
            let row = from.row - paging.starts[home] + Int((offset.height / step.height).rounded())
            cell = Cell(column: column, row: top + min(max(0, row), max(0, height - (spans[id]?.rows ?? 1))))
            turn(toward: x > paging.stride - 60 ? 1 : x < 60 ? -1 : 0)
        } else {
            dragOffset = offset
        }
        guard cell != target else { return }
        target = cell
        plan = { Placement.move(start, id: id, to: cell, spans: spans, columns: columns) }
        replan?.cancel()
        replan = Task {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, dragging == id, let next = plan?() else { return }
            plan = nil
            guard next != preview else { return }
            settle(from: preview ?? start, to: next)
            preview = next
        }
    }

    private func turn(toward direction: Int) {
        guard direction != edge else { return }
        edge = direction
        turning?.cancel()
        guard direction != 0 else { return }
        turning = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(550))
                guard !Task.isCancelled, let id = dragging, let last else { return }
                let next = page + direction
                guard next >= 0, next <= last.paging.starts.count else { return }
                withAnimation(Tiles.spring) {
                    page = next
                    pages = max(pages, next + 1)
                    target = nil
                    drag(id, offset: last.offset, at: last.x, step: last.step, cells: last.cells, spans: last.spans, columns: last.columns, paging: last.paging)
                }
            }
        }
    }

    /// Keeps each tile at its new cell for this width and lists them in reading order. A phone's arrangement is derived
    /// from that order, so there the new order is packed into the four-column layout instead.
    func drop(columns: Int, phone: Bool) {
        replan?.cancel()
        let shown = preview ?? origin ?? [:]
        if let plan { preview = plan() }
        settle(from: shown, to: preview == origin ? origin ?? [:] : preview ?? [:])
        turning?.cancel()
        defer { preview = nil; dragging = nil; dragOffset = .zero; origin = nil; target = nil; plan = nil; last = nil; edge = 0 }
        guard let preview, preview != origin else { return }
        let sorted = tiles.sorted { Placement.order(preview[$0.id] ?? Cell(column: 0, row: 0), preview[$1.id] ?? Cell(column: 0, row: 0)) }
        let cells = phone ? Placement.flow(sorted, columns: 4) : preview
        let key = phone ? "4" : String(columns)
        tiles = sorted.map { tile in
            var tile = tile
            if let cell = cells[tile.id] { tile.at[key] = cell }
            return tile
        }
        save()
    }

    private func settle(from: [String: Cell], to: [String: Cell]) {
        settling = to.reduce(into: [:]) { ranks, entry in
            guard let start = from[entry.key], start != entry.value else { return }
            ranks[entry.key] = Double(abs(start.column - entry.value.column) + abs(start.row - entry.value.row))
        }
        if let dragging { settling[dragging] = 999 }
        settled?.cancel()
        settled = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            settling = [:]
        }
    }

    // MARK: Saving

    /// Saves half a second after the last change, as the web editor does, so a burst of edits is one request.
    private func save() {
        saving?.cancel()
        let tiles = tiles, pageId = pageId, store = store
        saving = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            do {
                try await store.saveLayout(pageId: pageId, tiles: tiles)
                error = nil
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }

    /// Sends any change still waiting, for Done.
    func finish() async {
        guard let saving else { return }
        await saving.value
    }
}
