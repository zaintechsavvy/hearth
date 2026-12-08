import SwiftUI

/// One tile's settings while editing: its template, what it shows, and taking it off the page.
struct TileSettingsSheet: View {
    let tileId: String
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingRemove = false

    var body: some View {
        NavigationStack {
            if let tile = editor.tile(tileId) {
                let device = snapshot.device(tile.link)
                Form {
                    if let options = DashboardLayout.sizeOptions[tile.kind], options.count > 1 {
                        Section("Size") {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 12)], spacing: 12) {
                                ForEach(options, id: \.self) { option in
                                    let selected = option.size == tile.size && option.variant == tile.options.text("variant")
                                    Button {
                                        Haptics.tick()
                                        withAnimation(Tiles.spring) { editor.resize(tileId, to: option) }
                                    } label: {
                                        VStack(spacing: 8) {
                                            SizePreview(size: option.size, selected: selected)
                                            Text(option.label).font(.footnote.weight(.medium)).foregroundStyle(selected ? Color.primary : .secondary)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(selected ? .isSelected : [])
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    if device != nil {
                        Section {
                            Toggle("Show the room", isOn: binding(tile, "hideRoom", inverted: true))
                            Toggle("Show the status", isOn: binding(tile, "hideStatus", inverted: true))
                            if ["light", "switch", "fan", "lock", "cover", "binary_sensor", "event", "scene"].contains(tile.kind) {
                                Toggle("Glow in its colour when on", isOn: binding(tile, "glow", inverted: false))
                            }
                        } header: {
                            Text("On this tile")
                        } footer: {
                            Text("Its name, icon, and colour are set in Hearth on the web.")
                        }
                    }
                    Section {
                        Button(confirmingRemove ? "Remove \(tile.label ?? device?.name ?? "this tile")?" : "Remove from page", role: .destructive) {
                            guard confirmingRemove else { return withAnimation { confirmingRemove = true } }
                            editor.remove(tileId)
                            dismiss()
                        }
                    }
                }
                .navigationTitle(tile.label ?? device?.name ?? PlaceholderTile.title(tile.kind))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func binding(_ tile: Tile, _ key: String, inverted: Bool) -> Binding<Bool> {
        Binding {
            tile.options.flag(key) != inverted
        } set: { on in
            editor.setOption(tileId, key, on != inverted)
        }
    }
}

/// A tile's footprint drawn small, so a template reads at a glance.
struct SizePreview: View {
    let size: TileSize
    var selected = false

    var body: some View {
        let unit: CGFloat = 13, gap: CGFloat = 3
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(selected ? Color.primary : Color.primary.opacity(0.18))
            .frame(width: CGFloat(size.columns) * unit + CGFloat(size.columns - 1) * gap, height: CGFloat(size.rows) * unit + CGFloat(size.rows - 1) * gap)
            .frame(width: 4 * unit + 3 * gap, height: 4 * unit + 3 * gap)
    }
}
