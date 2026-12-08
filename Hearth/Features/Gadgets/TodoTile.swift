import SwiftUI

/// A Home Assistant list, such as the shopping list: add at the top, tick things off, and clear what is done.
struct TodoTile: View {
    let tile: Tile
    let list: Entity<Todo>
    @Environment(\.openTile) private var open

    var body: some View {
        TodoList(list: list, title: tile.label ?? list.name, limit: tile.size.rows * 3 - 2)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .tileSurface(.rest)
            .opacity(list.available ? 1 : 0.55)
            .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
    }
}

/// The list itself, shared by the tile and its sheet. Changes show at once and the list is read again after each.
struct TodoList: View {
    let list: Entity<Todo>
    let title: String
    var limit: Int?
    var header = true
    @Environment(HomeStore.self) private var store
    @State private var items: [TodoItem]?
    @State private var draft = ""
    @State private var error: String?

    private var open: [TodoItem] { (items ?? []).filter { !$0.done } }
    private var done: [TodoItem] { (items ?? []).filter(\.done) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if header {
                HStack(spacing: 10) {
                    TileBadge(symbol: "cart", tone: .rest, tint: .tile("green"), size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).font(.subheadline.weight(.medium)).lineLimit(1)
                        Text(error ?? (items == nil ? "Loading" : open.isEmpty ? "All done" : "\(open.count) to get"))
                            .font(.caption).foregroundStyle(error == nil ? Color.secondary : .red).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            } else if let error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            if list.can.add {
                HStack(spacing: 8) {
                    TextField("Add an item", text: $draft)
                        .font(.subheadline)
                        .submitLabel(.done)
                        .onSubmit(add)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                    Button(action: add) {
                        Image(systemName: "plus").font(.subheadline.weight(.semibold)).frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel("Add")
                }
            }
            let shown = open + done
            VStack(alignment: .leading, spacing: 2) {
                ForEach(limit.map { Array(shown.prefix(max(1, $0))) } ?? shown) { item in
                    Button {
                        Haptics.tick()
                        run(.todo(action: item.done ? "uncheck" : "check", item: item.uid)) { $0.uid == item.uid ? TodoItem(uid: $0.uid, summary: $0.summary, done: !$0.done) : $0 }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18))
                                .foregroundStyle(item.done ? Color.tile("green") : .secondary)
                                .contentTransition(.symbolEffect(.replace))
                            Text(item.summary).font(.subheadline).strikethrough(item.done).foregroundStyle(item.done ? .secondary : .primary).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 5)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(!list.can.check || item.uid.hasPrefix("pending-"))
                }
            }
            .animation(Tiles.spring, value: items)
            if !done.isEmpty, list.can.remove, limit == nil || shown.count <= limit ?? 0 {
                Button("Clear \(done.count) done") { clear() }.font(.caption.weight(.medium)).buttonStyle(.glass)
            }
            Spacer(minLength: 0)
        }
        .task(id: store.changes) { await load() }
    }

    private func load() async {
        do {
            items = try await store.fetch(GadgetPaths.device(list.id, "todo")) { $0.todoItems(list.id) }
        } catch {
            if items == nil { self.error = "The list did not load." }
        }
    }

    private func add() {
        let item = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !item.isEmpty else { return }
        draft = ""
        Haptics.tap()
        items = [TodoItem(uid: "pending-\(item)", summary: item, done: false)] + (items ?? [])
        run(.todo(action: "add", item: item), change: nil)
    }

    private func clear() {
        let gone = done
        items = open
        Task {
            for item in gone { try? await send(.todo(action: "remove", item: item.uid)) }
            await load()
        }
    }

    private func run(_ command: DeviceCommand, change: ((TodoItem) -> TodoItem)?) {
        if let change { items = items?.map(change) }
        Task {
            do { try await send(command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
            await load()
        }
    }

    private func send(_ command: DeviceCommand) async throws {
        try await store.send(.todo(list), command)
        if case .demo(let demo) = store.backend { demo.applyTodo(list.id, command) }
    }
}
