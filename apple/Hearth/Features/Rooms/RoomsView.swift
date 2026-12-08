import SwiftUI

/// The home's rooms in the order the dashboard and sidebar show them: add, rename, reorder, and remove.
struct RoomsView: View {
    @Environment(HomeStore.self) private var store
    @State private var naming: Naming?
    @State private var name = ""
    @State private var removing: String?
    @State private var error: String?

    private enum Naming: Identifiable {
        case add, rename(String)
        var id: String { if case .rename(let room) = self { "rename:\(room)" } else { "add" } }
    }

    private var rooms: [String] { store.snapshot?.rooms ?? [] }

    var body: some View {
        List {
            Section {
                ForEach(rooms, id: \.self) { room in
                    let count = store.snapshot?.devices.filter { $0.room == room }.count ?? 0
                    Button {
                        name = room
                        naming = .rename(room)
                    } label: {
                        LabeledContent(room, value: count == 1 ? "1 device" : "\(count) devices").foregroundStyle(.primary)
                    }
                    .swipeActions {
                        Button("Remove", role: .destructive) { removing = room }
                    }
                }
                .onMove { from, to in
                    var order = rooms
                    order.move(fromOffsets: from, toOffset: to)
                    run(.order(order))
                }
            } footer: {
                Text("Rooms come from Home Assistant and from Hearth. Renaming one moves its devices with it; removing one leaves them in no room.")
            }
            if let error { Text(error).foregroundStyle(.red).font(.footnote) }
        }
        .navigationTitle("Rooms")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add room", systemImage: "plus") {
                    name = ""
                    naming = .add
                }
            }
        }
        .alert(naming.map { if case .rename(let room) = $0 { "Rename \(room)" } else { "Add a room" } } ?? "", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return }
                switch naming {
                case .add?: run(.add(trimmed))
                case .rename(let room)? where room != trimmed: run(.rename(room, trimmed))
                default: break
                }
            }
        }
        .confirmationDialog("Remove \(removing ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if let removing { run(.remove(removing)) } }
        } message: {
            Text("Its devices stay, in no room.")
        }
    }

    private func run(_ change: HomeStore.RoomChange) {
        Task {
            do {
                try await store.change(change)
                error = nil
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }
}
