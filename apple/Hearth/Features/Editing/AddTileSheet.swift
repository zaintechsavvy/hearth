import SwiftUI

/// Everything a page can show: devices by room, Hearth's scenes, and the widgets that link to nothing.
struct AddTileSheet: View {
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private static let hiddenKinds: Set<String> = ["camera", "media_player", "person", "vacuum", "alarm", "todo"]

    private var onPage: Set<String> { Set(editor.tiles.compactMap(\.link)) }

    private var devices: [(room: String, devices: [Device])] {
        let matching = snapshot.devices.filter { device in
            device.available && (query.isEmpty || device.name.localizedCaseInsensitiveContains(query) || (device.room ?? "").localizedCaseInsensitiveContains(query))
        }
        let grouped = Dictionary(grouping: matching) { $0.room ?? "No room" }
        let order = snapshot.rooms + ["No room"]
        return grouped.keys.sorted { (order.firstIndex(of: $0) ?? .max, $0) < (order.firstIndex(of: $1) ?? .max, $1) }.map { ($0, grouped[$0, default: []].sorted { $0.name < $1.name }) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !snapshot.scenes.isEmpty, query.isEmpty {
                    Section("Scenes") {
                        ForEach(snapshot.scenes) { scene in
                            row(name: scene.name, detail: "\(scene.actions.count) devices", symbol: TileIcons.symbol(scene.icon ?? "clapperboard"), added: onPage.contains("scene:\(scene.id)")) {
                                add(kind: "scene", link: "scene:\(scene.id)", adjustable: false)
                            }
                        }
                    }
                }
                ForEach(devices, id: \.room) { group in
                    Section(group.room) {
                        ForEach(group.devices) { device in
                            row(name: device.name, detail: device.state.text, symbol: TileIcons.symbol(TileIcons.defaultStyle(device).icon), added: onPage.contains(device.id)) {
                                add(kind: device.kind, link: device.id, adjustable: device.hasLevel)
                            }
                        }
                    }
                }
                if query.isEmpty {
                    Section {
                        ForEach(DashboardLayout.widgets, id: \.kind) { widget in
                            row(name: widget.label, detail: nil, symbol: TileIcons.symbol(widget.icon), added: false) {
                                add(kind: widget.kind, link: nil, adjustable: false)
                            }
                        }
                    } header: {
                        Text("Widgets")
                    } footer: {
                        Text("Widgets other than Activity show in full in Hearth on the web for now.")
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Devices and rooms")
            .navigationTitle("Add a tile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
        }
    }

    private func row(name: String, detail: String?, symbol: String, added: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 28).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).foregroundStyle(.primary)
                    if let detail, !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(.secondary) }
                }
                Spacer()
                Image(systemName: added ? "checkmark" : "plus").foregroundStyle(added ? Color.secondary : Color.primary)
            }
        }
        .disabled(added)
    }

    private func add(kind: String, link: String?, adjustable: Bool) {
        Haptics.success()
        withAnimation(Tiles.spring) { editor.add(.new(kind: kind, link: link, size: DashboardLayout.defaultSize(kind, adjustable: adjustable))) }
        dismiss()
    }
}
