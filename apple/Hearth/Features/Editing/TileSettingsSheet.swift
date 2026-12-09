import SwiftUI

/// One tile's settings while editing: its size, what it shows, and taking it off the page.
struct TileSettingsSheet: View {
    let tileId: String
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingRemove = false
    @State private var name = ""

    private static let colors = ["amber", "orange", "rose", "violet", "blue", "teal", "green", "graphite"]

    var body: some View {
        NavigationStack {
            if let tile = editor.tile(tileId) {
                let device = snapshot.device(tile.link)
                let title = tile.label ?? device?.name ?? PlaceholderTile.title(tile.kind)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if let options = DashboardLayout.sizeOptions[tile.kind], options.count > 1 { sizes(tile, options) }
                        if let device { look(tile, device) }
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
                        Button(confirmingRemove ? "Remove \(title)?" : "Remove from page", role: .destructive) {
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
                .navigationTitle(title)
                .onAppear { name = tile.label ?? "" }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.thickMaterial)
        .accessibilityIdentifier("tile-settings")
    }

    private func sizes(_ tile: Tile, _ options: [SizeOption]) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(options, id: \.self) { option in
                let selected = option.size == tile.size && option.variant == tile.options.text("variant")
                Button {
                    Haptics.tick()
                    withAnimation(Tiles.spring) { editor.resize(tileId, to: option) }
                } label: {
                    VStack(spacing: 8) {
                        SizePreview(size: option.size, selected: selected, unit: options.count > 4 ? 10 : 15)
                        Text(option.label).font(.footnote.weight(.medium)).foregroundStyle(selected ? Color.primary : .secondary).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(selected ? 0.06 : 0)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(selected ? 1 : 0), lineWidth: 2))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    /// The tile's own name, icon and colour, which override the device's.
    private func look(_ tile: Tile, _ device: Device) -> some View {
        let style = TileIcons.defaultStyle(device)
        let icon = tile.icon ?? style.icon, color = tile.color ?? style.color
        return VStack(alignment: .leading, spacing: 14) {
            TextField(device.name, text: $name)
                .textFieldStyle(.plain)
                .padding(.horizontal, 16)
                .frame(height: 46)
                .background(.fill.quaternary, in: .rect(cornerRadius: 14, style: .continuous))
                .submitLabel(.done)
                .onSubmit { editor.style(tileId, label: name) }
                .onChange(of: name) { _, value in editor.style(tileId, label: value) }
                .accessibilityLabel("Name")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([icon] + TileIcons.names.filter { $0 != icon }, id: \.self) { name in
                        Button { editor.style(tileId, icon: name) } label: {
                            Image(systemName: TileIcons.symbol(name))
                                .font(.system(size: 17))
                                .frame(width: 40, height: 40)
                                .foregroundStyle(name == icon ? Color(uiColor: .systemBackground) : .primary)
                                .background(Circle().fill(name == icon ? Color.primary : Color.primary.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(name)
                        .accessibilityAddTraits(name == icon ? .isSelected : [])
                    }
                }
            }
            .scrollClipDisabled()
            HStack(spacing: 10) {
                ForEach(Self.colors, id: \.self) { name in
                    Button { editor.style(tileId, color: name) } label: {
                        Circle()
                            .fill(Color.tile(name))
                            .frame(width: 28, height: 28)
                            .padding(3)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(name == color ? 1 : 0), lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name.capitalized)
                    .accessibilityAddTraits(name == color ? .isSelected : [])
                }
            }
        }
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
    var unit: CGFloat = 15

    var body: some View {
        let gap: CGFloat = 3, side = 4 * unit + 3 * gap
        let columns = min(size.columns, 4)
        ZStack(alignment: .bottomLeading) {
            Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                ForEach(0..<4, id: \.self) { _ in
                    GridRow { ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.06)).frame(width: unit, height: unit) } }
                }
            }
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(selected ? Color.primary.opacity(0.8) : Color.primary.opacity(0.28))
                .frame(width: CGFloat(columns) * unit + CGFloat(columns - 1) * gap, height: CGFloat(size.rows) * unit + CGFloat(size.rows - 1) * gap)
        }
        .frame(width: side, height: side)
    }
}
