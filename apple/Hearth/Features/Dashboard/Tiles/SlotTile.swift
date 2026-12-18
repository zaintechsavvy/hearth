import SwiftUI

/// A spot a template keeps for a device of one kind: the kind's symbol and what to choose, drawn lighter than a tile.
/// A tap opens the tile's settings on the devices of that kind.
struct SlotTile: View {
    let tile: Tile
    let kind: String
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var editor: DashboardEditor?

    private static let nouns = ["media_player": "speaker", "binary_sensor": "sensor"]

    static func title(_ kind: String) -> String {
        let name = nouns[kind] ?? KindInfo.label(kind).lowercased()
        return "Choose \(name.first.map { "aeiou".contains($0) } == true ? "an" : "a") \(name)"
    }

    var body: some View {
        let title = Self.title(kind)
        let large = tile.size.rows > 1 && tile.size.columns > 1
        VStack(spacing: 6) {
            Image(systemName: TileIcons.symbol(KindInfo.all[kind]?.icon ?? "house"))
                .font(.system(size: large ? 28 : 20, weight: .light))
                .accessibilityHidden(true)
            if tile.size != TileSize(1, 1) {
                Text(title).font(.system(size: 13, weight: .medium)).multilineTextAlignment(.center).lineLimit(2)
            }
        }
        .foregroundStyle(.primary.opacity(0.6))
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Tiles.shape.fill(.ultraThinMaterial).opacity(0.6))
        .overlay(Tiles.shape.strokeBorder(Color.primary.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
        .tileGesture(onTap: choose, onHold: nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("slot-\(kind)")
        .sheet(isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } })) {
            if let editor, let snapshot = store.snapshot {
                TileSettingsSheet(tileId: tile.id, editor: editor, snapshot: snapshot, phone: sizeClass == .compact || UIDevice.current.userInterfaceIdiom == .phone)
            }
        }
    }

    private func choose() {
        Haptics.tap()
        guard let snapshot = store.snapshot, let page = snapshot.pages.first(where: { $0.layout.contains { $0.id == tile.id } }) else { return }
        editor = DashboardEditor(store: store, pageId: page.id, tiles: DashboardLayout.resolve(page.layout, devices: snapshot.devices))
    }
}
