import SwiftUI

/// Everything a page can show, one tap to add: devices by room, Hearth's scenes, then the widgets that link to nothing.
/// A new tile takes the first free spot.
struct AddTileSheet: View {
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private struct Choice: Identifiable {
        var id: String
        var name: String
        var detail: String?
        var icon: String
        var color: String
        var kind: String
        var link: String?
        var adjustable = false
    }

    private var onPage: Set<String> { Set(editor.tiles.compactMap(\.link)) }

    private func matches(_ words: String?...) -> Bool {
        query.isEmpty || words.contains { $0?.localizedCaseInsensitiveContains(query) == true }
    }

    private var rooms: [(room: String, choices: [Choice])] {
        let devices = snapshot.devices.filter { $0.available && matches($0.name, $0.room, KindInfo.label($0.kind)) }
        let grouped = Dictionary(grouping: devices) { $0.room ?? "No room" }
        let order = snapshot.rooms + ["No room"]
        return grouped.keys.sorted { (order.firstIndex(of: $0) ?? .max, $0) < (order.firstIndex(of: $1) ?? .max, $1) }.map { room in
            (room, grouped[room, default: []].sorted { $0.name < $1.name }.map { device in
                let style = TileIcons.defaultStyle(device)
                return Choice(id: device.id, name: device.name, detail: device.state.text, icon: style.icon, color: style.color, kind: device.kind, link: device.id, adjustable: device.hasLevel)
            })
        }
    }

    private var scenes: [Choice] {
        snapshot.scenes.filter { matches($0.name) }.map {
            Choice(id: "scene:\($0.id)", name: $0.name, detail: "\($0.actions.count) devices", icon: $0.icon ?? "clapperboard", color: "violet", kind: "scene", link: "scene:\($0.id)")
        }
    }

    private var widgets: [Choice] {
        DashboardLayout.widgets.filter { matches($0.label) }.map {
            Choice(id: $0.kind, name: $0.label, icon: $0.icon, color: DashboardLayout.kindInfo[$0.kind]?.color ?? "graphite", kind: $0.kind)
        }
    }

    var body: some View {
        let rooms = rooms, scenes = scenes, widgets = widgets
        NavigationStack {
            List {
                ForEach(rooms, id: \.room) { group in
                    Section(group.room) { ForEach(group.choices) { row($0) } }
                }
                if !scenes.isEmpty { Section("Scenes") { ForEach(scenes) { row($0) } } }
                if !widgets.isEmpty { Section("Widgets") { ForEach(widgets) { row($0) } } }
            }
            .overlay {
                if rooms.isEmpty, scenes.isEmpty, widgets.isEmpty { ContentUnavailableView.search(text: query) }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Devices, rooms, and widgets")
            .navigationTitle("Add a tile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Templates") { editor.sheet = .templates } }
                ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } }
            }
        }
    }

    private func row(_ choice: Choice) -> some View {
        let added = choice.link.map(onPage.contains) ?? false
        return Button { add(choice) } label: {
            HStack(spacing: 12) {
                TilePreviewIcon(icon: choice.icon, color: choice.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(choice.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                    if let detail = choice.detail, !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                if added { Text("Added").font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .disabled(added)
        .accessibilityIdentifier("add-\(choice.id)")
    }

    private func add(_ choice: Choice) {
        Haptics.tap()
        withAnimation(Tiles.spring) { editor.add(.new(kind: choice.kind, link: choice.link, size: DashboardLayout.defaultSize(choice.kind, adjustable: choice.adjustable))) }
        dismiss()
    }
}

/// A tile's icon on a small square of its colour, the way the web lists what can be added.
struct TilePreviewIcon: View {
    let icon: String
    let color: String

    var body: some View {
        let tint = color == "graphite" ? Color.primary.opacity(0.7) : Color.tile(color)
        Image(systemName: TileIcons.symbol(icon))
            .font(.system(size: 15))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(0.14)))
    }
}
