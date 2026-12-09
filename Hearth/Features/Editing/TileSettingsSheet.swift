import SwiftUI

/// One tile's settings while editing: its size, what it shows, and taking it off the page.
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
                let name = tile.label ?? device?.name ?? PlaceholderTile.title(tile.kind)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if let options = DashboardLayout.sizeOptions[tile.kind], options.count > 1 { sizes(tile, options) }
                        if device != nil {
                            VStack(spacing: 0) {
                                Toggle("Show the room", isOn: binding(tile, "hideRoom", inverted: true)).padding(.vertical, 10)
                                Divider()
                                Toggle("Show the status", isOn: binding(tile, "hideStatus", inverted: true)).padding(.vertical, 10)
                                if ["light", "switch", "fan", "lock", "cover", "binary_sensor", "event", "scene"].contains(tile.kind) {
                                    Divider()
                                    Toggle("Glow in its colour when on", isOn: binding(tile, "glow", inverted: false)).padding(.vertical, 10)
                                }
                            }
                            .padding(.horizontal, 16)
                            .background(.fill.quaternary, in: .rect(cornerRadius: 18, style: .continuous))
                        }
                        Button(confirmingRemove ? "Remove \(name)?" : "Remove from page", role: .destructive) {
                            guard confirmingRemove else { return withAnimation(Tiles.fade) { confirmingRemove = true } }
                            withAnimation(Tiles.spring) { editor.remove(tileId) }
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .accessibilityIdentifier("remove-tile")
                    }
                    .padding(20)
                }
                .scrollBounceBehavior(.basedOnSize)
                .navigationTitle(name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("tile-settings")
    }

    private func sizes(_ tile: Tile, _ options: [SizeOption]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 10) {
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
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? Color.primary.opacity(0.08) : .clear))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .scrollClipDisabled()
    }

    private func binding(_ tile: Tile, _ key: String, inverted: Bool) -> Binding<Bool> {
        Binding {
            tile.options.flag(key) != inverted
        } set: { on in
            editor.setOption(tileId, key, on != inverted)
        }
    }
}

/// A tile's footprint drawn small on a four by four grid, so a size reads at a glance.
struct SizePreview: View {
    let size: TileSize
    var selected = false

    var body: some View {
        let unit: CGFloat = 16, gap: CGFloat = 3
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        shape
            .fill(selected ? Color.primary.opacity(0.75) : Color.primary.opacity(0.16))
            .frame(width: CGFloat(min(size.columns, 4)) * unit + CGFloat(min(size.columns, 4) - 1) * gap, height: CGFloat(size.rows) * unit + CGFloat(size.rows - 1) * gap)
            .frame(width: 4 * unit + 3 * gap, height: 4 * unit + 3 * gap, alignment: .bottomLeading)
    }
}
