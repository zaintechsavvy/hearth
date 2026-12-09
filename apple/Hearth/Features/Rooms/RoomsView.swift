import SwiftUI

/// The home's rooms in the order the dashboard and sidebar show them: add, rename, reorder, and remove, as the web's Rooms.
struct RoomsView: View {
    @Environment(HomeStore.self) private var store
    @State private var renaming: String?
    @State private var name = ""
    @State private var newRoom = ""
    @State private var error: String?

    private var rooms: [String] { store.snapshot?.rooms ?? [] }

    var body: some View {
        SettingsPage(title: "Rooms", description: "Rename, reorder, or add rooms.") {
            SettingsPanel {
                if rooms.isEmpty {
                    SettingsEmpty(icon: "door.left.hand.open", title: "No rooms yet", description: "Rooms come from your Home Assistant areas, or add your own below.")
                }
                ForEach(Array(rooms.enumerated()), id: \.element) { index, room in
                    let count = store.snapshot?.devices.filter { $0.room == room }.count ?? 0
                    HStack(spacing: 4) {
                        Button {
                            name = room
                            renaming = room
                        } label: {
                            RowText(title: room, meta: count == 0 ? "Empty" : count == 1 ? "1 device" : "\(count) devices").contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Renames the room")
                        Button("Move \(room) up", systemImage: "arrow.up") { move(index, by: -1) }.disabled(index == 0)
                        Button("Move \(room) down", systemImage: "arrow.down") { move(index, by: 1) }.disabled(index == rooms.count - 1)
                        ConfirmButton(label: "Remove", prompt: count > 0 ? "Move \(count) to no room?" : "Remove \(room)?") { await run(.remove(room)) }
                            .padding(.leading, 4)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.settings(.ghost, small: true))
                    .rowInsets()
                }
                HStack(alignment: .bottom, spacing: 12) {
                    SettingsField(label: "New room", problem: error) {
                        TextField("Nursery", text: $newRoom).submitLabel(.done).onSubmit(add)
                    }
                    Button("Add", systemImage: "plus", action: add)
                        .buttonStyle(.settings())
                        .disabled(newRoom.trimmingCharacters(in: .whitespaces).isEmpty)
                        .padding(.bottom, error == nil ? 0 : 22)
                }
                .rowInsets()
            }
        }
        .alert("Rename \(renaming ?? "")", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                if let room = renaming, !trimmed.isEmpty, trimmed != room { Task { await run(.rename(room, trimmed)) } }
            }
        }
    }

    private func move(_ index: Int, by offset: Int) {
        var order = rooms
        order.swapAt(index, index + offset)
        Haptics.tick()
        Task { await run(.order(order)) }
    }

    private func add() {
        let trimmed = newRoom.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        Task { if await run(.add(trimmed)) { newRoom = "" } }
    }

    @discardableResult
    private func run(_ change: HomeStore.RoomChange) async -> Bool {
        do {
            try await store.change(change)
            error = nil
            return true
        } catch {
            Haptics.error()
            self.error = error.localizedDescription
            return false
        }
    }
}
