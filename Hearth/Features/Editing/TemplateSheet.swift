import SwiftUI

/// The starting layouts, each filled with this home's devices by the server and drawn small before it is chosen.
struct TemplateSheet: View {
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    @Environment(\.dismiss) private var dismiss
    @State private var templates: [LayoutTemplate]?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let error {
                        ContentUnavailableView("Templates are unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
                    } else if templates == nil {
                        ProgressView().padding(.top, 60)
                    }
                    ForEach(templates ?? []) { template in
                        Button { choose(template) } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                LayoutPreview(tiles: DashboardLayout.resolve(template.tiles, devices: snapshot.devices))
                                Text(template.name).font(.headline.weight(.medium))
                                Text(template.usable ? template.description : "Nothing in this home fits it yet").font(.subheadline).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Tiles.radius))
                        }
                        .buttonStyle(.plain)
                        .disabled(!template.usable)
                        .opacity(template.usable ? 1 : 0.5)
                    }
                    Text("Choosing one replaces this page's tiles. You can undo it for a few seconds.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                .padding(20)
            }
            .navigationTitle("Start from a template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
            .task {
                do { templates = try await editor.store.templates() } catch { self.error = error.localizedDescription }
            }
        }
    }

    private func choose(_ template: LayoutTemplate) {
        Haptics.success()
        withAnimation(Tiles.spring) { editor.replace(with: DashboardLayout.resolve(template.tiles, devices: snapshot.devices), label: "\(template.name) layout applied") }
        dismiss()
    }
}

/// A layout on the eight-column grid, each tile a rounded block.
struct LayoutPreview: View {
    let tiles: [Tile]

    var body: some View {
        let cells = Placement.arrange(tiles, columns: 8, placed: true)
        GeometryReader { proxy in
            let gap: CGFloat = 4, unit = (proxy.size.width - 7 * gap) / 8
            ForEach(tiles) { tile in
                let cell = cells[tile.id] ?? Cell(column: 0, row: 0)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(tile.link == nil ? 0.1 : 0.2))
                    .frame(width: CGFloat(tile.size.columns) * unit + CGFloat(tile.size.columns - 1) * gap, height: CGFloat(tile.size.rows) * unit + CGFloat(tile.size.rows - 1) * gap)
                    .offset(x: CGFloat(cell.column) * (unit + gap), y: CGFloat(cell.row) * (unit + gap))
            }
        }
        .aspectRatio(8 / CGFloat(max(3, tiles.map { (cells[$0.id]?.row ?? 0) + $0.size.rows }.max() ?? 1)), contentMode: .fit)
    }
}
