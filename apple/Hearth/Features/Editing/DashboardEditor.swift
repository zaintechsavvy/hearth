import Foundation
import Observation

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
    var dragOffset: CGSize = .zero
    var sheet: Sheet?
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

    func remove(_ id: String) {
        tiles.removeAll { $0.id == id }
        save()
    }

    func resize(_ id: String, to option: SizeOption) {
        update(id) {
            $0.size = option.size
            $0.options["variant"] = option.variant.map(JSONValue.string)
        }
    }

    func setOption(_ id: String, _ key: String, _ on: Bool) {
        update(id) { $0.options[key] = on ? .bool(true) : nil }
    }

    func add(_ tile: Tile) {
        tiles.append(tile)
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

    /// Where every tile lands if the dragged one is dropped `offset` from where it started, at this many columns.
    func drag(_ id: String, offset: CGSize, step: CGSize, columns: Int) {
        let cells = Placement.arrange(tiles, columns: columns, placed: true)
        guard let origin = cells[id] else { return }
        dragging = id
        dragOffset = offset
        let target = Cell(column: origin.column + Int((offset.width / step.width).rounded()), row: max(0, origin.row + Int((offset.height / step.height).rounded())))
        let spans = Dictionary(uniqueKeysWithValues: tiles.map { ($0.id, $0.size) })
        let next = Placement.move(cells, id: id, to: target, spans: spans, columns: columns)
        if next != preview {
            if preview != nil { Haptics.tick() }
            preview = next
        }
    }

    /// Keeps each tile at its new cell for this width, and lists them in reading order so narrower grids follow.
    func drop(columns: Int) {
        defer { preview = nil; dragging = nil; dragOffset = .zero }
        guard let preview, preview != Placement.arrange(tiles, columns: columns, placed: true) else { return }
        let key = String(columns)
        tiles = tiles.map { tile in
            var tile = tile
            if let cell = preview[tile.id] { tile.at[key] = cell }
            return tile
        }
        .sorted { Placement.order(preview[$0.id] ?? Cell(column: 0, row: 0), preview[$1.id] ?? Cell(column: 0, row: 0)) }
        Haptics.tap()
        save()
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
