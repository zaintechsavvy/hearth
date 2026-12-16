import SwiftUI

/// The starting layouts, each filled with this home's devices by the server. Choosing one asks before it replaces the
/// tiles already on the page, and can be undone right after.
struct TemplateSheet: View {
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    @Environment(\.dismiss) private var dismiss
    @State private var templates: [LayoutTemplate]?
    @State private var error: String?
    @State private var pending: LayoutTemplate?

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if let pending { confirm(pending) } else { choices }
                }
                .padding(20)
                .animation(Tiles.spring, value: pending)
            }
            .navigationTitle(pending.map { "Replace this page with \($0.name)?" } ?? "Start from a template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
            .task {
                do { templates = try await editor.store.templates() } catch { self.error = error.localizedDescription }
            }
        }
        .presentationSizing(.form)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Each one is filled with your own devices. Anything it has no device for is left out.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let error {
                ContentUnavailableView("Templates are unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if templates == nil {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(templates ?? []) { template in
                    TemplateCard(template: template, snapshot: snapshot) { choose(template) }
                }
            }
        }
    }

    private func confirm(_ template: LayoutTemplate) -> some View {
        let count = editor.tiles.count
        return VStack(alignment: .leading, spacing: 18) {
            Text("Its \(count) \(count == 1 ? "tile is" : "tiles are") swapped for \(template.tiles.count), linked to your own devices. You can undo it right after.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            LayoutPreview(tiles: tiles(template), snapshot: snapshot)
                .frame(maxWidth: 560)
                .padding(16)
                .glassEffect(.regular, in: .rect(cornerRadius: Tiles.radius))
            HStack(spacing: 12) {
                Spacer()
                Button("Back") { pending = nil }.buttonStyle(.glass)
                Button("Replace \(count) \(count == 1 ? "tile" : "tiles")", role: .destructive) { apply(template) }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity)
    }

    private func tiles(_ template: LayoutTemplate) -> [Tile] { DashboardLayout.resolve(template.tiles, devices: snapshot.devices) }

    private func choose(_ template: LayoutTemplate) {
        Haptics.tick()
        if editor.tiles.isEmpty { apply(template) } else { pending = template }
    }

    private func apply(_ template: LayoutTemplate) {
        Haptics.success()
        withAnimation(Tiles.spring) { editor.replace(with: tiles(template), label: "\(template.name) layout applied") }
        dismiss()
    }
}

/// A template to choose: its layout scaled into a 2:1 box, its name, and two lines on what it holds, so every card in a
/// grid is the same height.
struct TemplateCard: View {
    let template: LayoutTemplate
    let snapshot: HomeSnapshot
    var selected = false
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 10) {
                Color.clear
                    .aspectRatio(2, contentMode: .fit)
                    .overlay { LayoutPreview(tiles: DashboardLayout.resolve(template.tiles, devices: snapshot.devices), snapshot: snapshot) }
                Text(template.name).font(.headline.weight(.medium)).lineLimit(1)
                Text(template.usable ? template.description : "Nothing connected fits it yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Tiles.radius))
            .overlay { if selected { RoundedRectangle(cornerRadius: Tiles.radius, style: .continuous).strokeBorder(.primary, lineWidth: 2) } }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .disabled(!template.usable)
        .opacity(template.usable ? 1 : 0.5)
    }
}

/// A layout drawn small on the eight-column grid: each tile a block tinted by its kind's colour with its icon, and
/// faint where no device of this home fills it.
struct LayoutPreview: View {
    let tiles: [Tile]
    let snapshot: HomeSnapshot

    var body: some View {
        let cells = Placement.arrange(tiles, columns: 8, placed: true)
        let rows = max(4, tiles.map { (cells[$0.id]?.row ?? 0) + $0.size.rows }.max() ?? 1)
        GeometryReader { proxy in
            let gap: CGFloat = 4, unit = (proxy.size.width - 7 * gap) / 8
            ForEach(tiles) { tile in
                block(tile, unit: unit, gap: gap)
                    .offset(x: CGFloat((cells[tile.id] ?? Cell(column: 0, row: 0)).column) * (unit + gap), y: CGFloat((cells[tile.id] ?? Cell(column: 0, row: 0)).row) * (unit + gap))
            }
        }
        .aspectRatio(8 / CGFloat(rows), contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func block(_ tile: Tile, unit: CGFloat, gap: CGFloat) -> some View {
        let info = DashboardLayout.kindInfo[tile.kind] ?? (icon: "house", color: "graphite")
        let filled = tile.link == nil || tile.link?.hasPrefix("scene:") == true || snapshot.device(tile.link) != nil
        let swatch = info.color == "graphite" ? Color.primary.opacity(0.6) : Color.tile(info.color)
        return RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(swatch.opacity(0.18))
            .overlay {
                Image(systemName: TileIcons.symbol(info.icon))
                    .font(.system(size: tile.size.columns * tile.size.rows > 1 ? 13 : 9, weight: .semibold))
                    .foregroundStyle(swatch)
            }
            .opacity(filled ? 1 : 0.4)
            .frame(width: CGFloat(tile.size.columns) * unit + CGFloat(tile.size.columns - 1) * gap, height: CGFloat(tile.size.rows) * unit + CGFloat(tile.size.rows - 1) * gap)
    }
}
