import SwiftUI

/// The home's rooms in the order the dashboard and sidebar show them: add, rename, reorder, and remove, as the web's Rooms.
struct RoomsView: View {
    @Environment(HomeStore.self) private var store
    @State private var renaming: String?
    @State private var adding = false
    @State private var removing: String?
    @State private var name = ""
    @State private var error: String?

    private var rooms: [String] { store.snapshot?.rooms ?? [] }

    private func count(_ room: String) -> Int { store.snapshot?.devices.filter { $0.room == room }.count ?? 0 }

    var body: some View {
        List {
            Section {
                ForEach(rooms, id: \.self, content: row)
                    .onMove { from, to in
                        var order = rooms
                        order.move(fromOffsets: from, toOffset: to)
                        Haptics.tick()
                        Task { await run(.order(order)) }
                    }
                AddRow(title: "Add Room") { name = ""; adding = true }
            } footer: {
                GlassFooter(rooms.isEmpty ? "Rooms come from your Home Assistant areas, or add your own." : "Tap a room to rename it.")
            }
            .glassRows()
            if let error {
                Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }.glassRows()
            }
        }
        .listStyle(.insetGrouped)
        .glassBackdrop()
        .calmChange(rooms)
        .calmChange(error)
        .toolbar { if rooms.count > 1 { EditButton() } }
        .alert("Rename Room", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                if let room = renaming, !trimmed.isEmpty, trimmed != room { Task { await run(.rename(room, trimmed)) } }
            }
        }
        .alert("Add Room", isPresented: $adding) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Add") {
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { Task { await run(.add(trimmed)) } }
            }
        }
        .confirmationDialog("Remove \(removing ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { room in
            Button("Remove Room", role: .destructive) { Task { await run(.remove(room)) } }
        } message: { room in
            let count = count(room)
            if count > 0 { Text("Its \(count == 1 ? "device moves" : "\(count) devices move") to no room.") }
        }
    }

    private func row(_ room: String) -> some View {
        let count = count(room)
        return Button {
            name = room
            renaming = room
        } label: {
            LabeledContent(room, value: count == 0 ? "Empty" : "\(count)").foregroundStyle(.primary)
        }
        .accessibilityValue(count == 0 ? "Empty" : count == 1 ? "1 device" : "\(count) devices")
        .accessibilityHint("Renames the room")
        .accessibilityAction(named: "Move Up") { move(room, by: -1) }
        .accessibilityAction(named: "Move Down") { move(room, by: 1) }
        .accessibilityAction(named: "Remove") { removing = room }
        .swipeActions { Button("Remove", systemImage: "trash") { removing = room }.tint(.red) }
    }

    private func move(_ room: String, by offset: Int) {
        guard let index = rooms.firstIndex(of: room), rooms.indices.contains(index + offset) else { return }
        var order = rooms
        order.swapAt(index, index + offset)
        Task { await run(.order(order)) }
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
