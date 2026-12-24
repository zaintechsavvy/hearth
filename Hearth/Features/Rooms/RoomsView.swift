import SwiftUI

/// The home's rooms in the order the dashboard and sidebar show them: add, rename, reorder, and remove, as the web's Rooms,
/// each opening to its devices.
struct RoomsView: View {
    @Environment(HomeStore.self) private var store
    @State private var expanded: Set<String> = []
    /// Rooms close while reordering, so only rooms can be dragged.
    @State private var editMode = EditMode.inactive
    @State private var renaming: String?
    @State private var adding = false
    @State private var removing: String?
    @State private var name = ""
    @State private var error: String?

    private var rooms: [String] { store.snapshot?.rooms ?? [] }

    /// Each room's devices by name, from the devices as placed, so an Apple Home device counts in its tile's room.
    private var devices: [String: [Device]] {
        Dictionary(grouping: (store.snapshot?.devices ?? []).filter { $0.room != nil }) { $0.room ?? "" }
            .mapValues { $0.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    }

    /// Rooms a device is in, as an Apple Home room can be, that the home's list leaves out.
    private var unlisted: [String] { store.snapshot.map { Place.unlisted($0.devices.compactMap(\.room), $0) } ?? [] }

    private func count(_ room: String) -> Int { store.snapshot?.devices.count(where: { $0.room == room }) ?? 0 }

    var body: some View {
        let devices = devices
        List {
            Section {
                ForEach(rooms, id: \.self) { row($0, devices: devices[$0] ?? []) }
                    .onMove { from, to in
                        var order = rooms
                        order.move(fromOffsets: from, toOffset: to)
                        Haptics.tick()
                        Task { await run(.order(order)) }
                    }
                ForEach(unlisted, id: \.self) { appleHomeRow($0, devices: devices[$0] ?? []) }
                    .moveDisabled(true)
                AddRow(title: "Add Room") { name = ""; adding = true }
            } footer: {
                GlassFooter(rooms.isEmpty ? "Rooms come from your Home Assistant areas, or add your own."
                    : "Tap a room to see its devices, or touch and hold it to rename it. A room shows on the Home screen once one of its devices has a tile.")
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
        .environment(\.editMode, $editMode)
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

    private func row(_ room: String, devices: [Device]) -> some View {
        let count = devices.count
        return group(room, devices: devices) {
            LabeledContent(room, value: count == 0 ? "Empty" : "\(count)")
                .contextMenu {
                    Button("Rename…", systemImage: "pencil") { rename(room) }
                    Button("Remove Room…", systemImage: "trash", role: .destructive) { removing = room }
                }
                .accessibilityValue(count == 0 ? "Empty" : count == 1 ? "1 device" : "\(count) devices")
                .accessibilityAction(named: "Rename") { rename(room) }
                .accessibilityAction(named: "Move Up") { move(room, by: -1) }
                .accessibilityAction(named: "Move Down") { move(room, by: 1) }
                .accessibilityAction(named: "Remove") { removing = room }
                .swipeActions {
                    Button("Remove", systemImage: "trash") { removing = room }.tint(.red)
                    Button("Rename", systemImage: "pencil") { rename(room) }.tint(.gray)
                }
        }
    }

    /// A room only Apple Home names, missing from the home's list: it follows Apple Home, so Hearth cannot rename, move, or remove it.
    private func appleHomeRow(_ room: String, devices: [Device]) -> some View {
        group(room, devices: devices) {
            LabeledContent {
                Text("\(devices.count)")
            } label: {
                Text(room)
                Text("Apple Home")
            }
            .accessibilityValue(devices.count == 1 ? "1 device" : "\(devices.count) devices")
        }
    }

    private func group(_ room: String, devices: [Device], @ViewBuilder label: () -> some View) -> some View {
        DisclosureGroup(isExpanded: Binding(get: { !editMode.isEditing && expanded.contains(room) }, set: { open in
            withAnimation(Motion.gentle) { if open { expanded.insert(room) } else { expanded.remove(room) } }
        })) {
            if devices.isEmpty {
                Text("No devices").foregroundStyle(.secondary)
            } else {
                ForEach(devices) { device in
                    Label(device.name, systemImage: TileIcons.symbol(TileIcons.defaultStyle(device).icon))
                        .swipeActions {
                            if !device.isHomeKit {
                                Button("Remove from Room") { remove(device) }.tint(.gray)
                            }
                        }
                }
            }
        } label: {
            label()
        }
    }

    private func rename(_ room: String) {
        name = room
        renaming = room
    }

    /// Takes a device out of its room in Hearth only; an Apple Home device's room follows Apple Home and its tile, so it has no such action.
    private func remove(_ device: Device) {
        Haptics.tick()
        Task {
            do {
                try await store.move(device.id, to: "")
                error = nil
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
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
