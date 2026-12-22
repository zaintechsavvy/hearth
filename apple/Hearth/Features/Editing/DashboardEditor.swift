import SwiftUI

/// One page being edited: its tiles as they will be saved, the drag in progress, and the last layout to undo to.
@MainActor
@Observable
final class DashboardEditor {
    enum Sheet: Identifiable {
        case tile(String), add, templates, scene

        var id: String {
            switch self {
            case .tile(let id): "tile:\(id)"
            case .add: "add"
            case .templates: "templates"
            case .scene: "scene"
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

    /// On a phone the pick is the tile's phone template; elsewhere it is the size every other screen shares, and a phone
    /// with no template of its own keeps the one it draws now.
    /// Renames the tile's device everywhere, rather than naming this tile alone, so Activity and every other screen use
    /// the same name; an empty name gives it back the integration's.
    func rename(_ id: String, device: Device, to name: String) {
        guard let tile = tile(id) else { return }
        let typed = name.trimmingCharacters(in: .whitespaces)
        let source = device.base.sourceName ?? device.name
        let next = typed.isEmpty || typed == source ? nil : typed
        if device.isHomeKit {
            if tile.label != next { update(id) { $0.label = next } }
            return
        }
        guard next ?? source != device.name || tile.label != nil else { return }
        if tile.label != nil { update(id) { $0.label = nil } }
        Task {
            do {
                try await store.rename(device.id, to: next)
                error = nil
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }

    func resize(_ id: String, to option: SizeOption, phone: Bool) {
        update(id) {
            if phone { return $0.phone = PhoneTemplate(size: option.size, variant: option.variant) }
            if $0.phone == nil { $0.phone = PhoneLayout.frozen($0) }
            $0.size = option.size
            $0.options["variant"] = option.variant.map(JSONValue.string)
        }
    }

    /// Moves the tile's device to a room in Hearth, adding the room to the home's list when it is new. An Apple Home
    /// device's room is its tile's, as its name is, so the accessory stays where it is in Apple Home.
    func place(_ id: String, device: Device, in room: String) {
        let own = device.isHomeKit && room == appleHomeRoom(device) ?? ""
        if device.isHomeKit { update(id) { $0.options["room"] = own ? nil : .string(room) } }
        let store = store
        Task {
            do {
                if device.isHomeKit {
                    if !own, store.snapshot?.rooms.contains(room) == false { try await store.change(HomeStore.RoomChange.add(room)) }
                } else {
                    try await store.move(device.id, to: room)
                }
                error = nil
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }

    func appleHomeRoom(_ device: Device) -> String? { store.homeKit?.devices.first { $0.id == device.id }?.room }

    func setOption(_ id: String, _ key: String, _ on: Bool) {
        update(id) { $0.options[key] = on ? .bool(true) : nil }
    }

    func setValue(_ id: String, _ key: String, _ value: JSONValue?) {
        update(id) { $0.options[key] = value }
    }

    func setWhen(_ id: String, _ when: TileWhen?) {
        update(id) { $0.when = when?.device == nil && when?.screen == nil ? nil : when }
    }

    /// Follows its device to another on/off kind, wearing that kind's icon, and to a size the kind can take.
    func show(_ id: String, as kind: String, icon: String?) {
        update(id) { tile in
            if let icon { tile.icon = icon }
            Self.become(kind, &tile)
        }
    }

    /// Links a tile, and a filled placeholder takes its device's kind, keeping its size when that kind allows it.
    func relink(_ id: String, to link: String, kind: String? = nil) {
        update(id) { tile in
            tile.link = link
            tile.label = nil
            if let kind { Self.become(kind, &tile) }
        }
    }

    private static func become(_ kind: String, _ tile: inout Tile) {
        guard let sizes = DashboardLayout.sizeOptions[kind]?.map(\.size) else { return }
        tile.kind = kind
        if !sizes.contains(tile.size) { tile.size = DashboardLayout.defaultSize(kind, adjustable: false) }
        if let phone = tile.phone, !sizes.contains(phone.size) { tile.phone = nil }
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
    /// Where the finger holds the tile, in the tile's own points.
    @ObservationIgnored private var grip = CGPoint.zero
    @ObservationIgnored private var target: (over: Cell, landing: Cell)?
    @ObservationIgnored private var planned: [String: Cell]?
    /// The offset the finger last came to rest at.
    @ObservationIgnored private var rest: CGSize?
    @ObservationIgnored private var replan: Task<Void, Never>?
    @ObservationIgnored private var settled: Task<Void, Never>?

    /// Follows the finger, and moves other tiles only once the finger has rested for a moment, so passing over tiles on
    /// the way leaves them alone. Every plan starts from where the tiles were when the drag began.
    func drag(_ id: String, offset: CGSize, at point: CGPoint, step: CGSize, cells: [String: Cell], spans: [String: TileSize], columns: Int, phone: Bool) {
        let start = origin ?? cells
        guard let from = start[id] else { return }
        if origin == nil { grip = point }
        origin = start
        dragging = id
        dragOffset = offset
        let landing = Cell(column: from.column + Int((offset.width / step.width).rounded()), row: max(0, from.row + Int((offset.height / step.height).rounded())))
        let over = Cell(column: Int(((CGFloat(from.column) * step.width + grip.x + offset.width) / step.width).rounded(.down)),
                        row: Int(((CGFloat(from.row) * step.height + grip.y + offset.height) / step.height).rounded(.down)))
        if target?.over != over || target?.landing != landing {
            target = (over, landing)
            planned = Placement.plan(start, id: id, over: over, landing: landing, spans: spans, columns: columns, packed: phone)
        }
        if let rest, hypot(offset.width - rest.width, offset.height - rest.height) < 12 { return }
        rest = offset
        replan?.cancel()
        replan = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, dragging == id, let next = planned, next != (preview ?? start) else { return }
            settle(from: preview ?? start, to: next)
            preview = next
        }
    }

    /// Keeps each tile at its new cell for this width and lists them in reading order. A phone's arrangement is derived
    /// from that order, so there the new order is packed into the four-column layout instead.
    func drop(columns: Int, phone: Bool) {
        replan?.cancel()
        let shown = preview ?? origin ?? [:]
        if let planned { preview = planned }
        settle(from: shown, to: preview == origin ? origin ?? [:] : preview ?? [:])
        defer { preview = nil; dragging = nil; dragOffset = .zero; origin = nil; target = nil; planned = nil; rest = nil }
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
