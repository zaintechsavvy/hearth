import SwiftUI

/// A Hearth scene: one tap sets every device in it, and the tile says how that went.
struct SceneTile: View {
    let tile: Tile
    let scene: HearthScene
    @Environment(HomeStore.self) private var store
    @State private var running = false
    @State private var status: String?
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var symbol: String { TileIcons.symbol(tile.icon ?? scene.icon ?? "clapperboard") }
    private var tint: Color { Color.tile(tile.color ?? scene.color ?? HearthScene.defaultColor) }
    private var tone: TileTone { running || status == "Done" ? .on : .rest }
    private var count: Int { Set(scene.actions.map(\.deviceId)).count }
    private var type: TileType { TileType(tile.size, regular: sizeClass == .regular) }
    private var meta: String { running ? "Running" : status ?? "\(count) \(count == 1 ? "device" : "devices")" }

    var body: some View {
        Group {
            if tile.size.rows == 1, tile.size.columns > 1 {
                HStack(spacing: 12) {
                    TileBadge(symbol: symbol, tone: tone, tint: tint, size: type.badge)
                    TileCaption(name: tile.label ?? scene.name, state: meta, type: type, ink: tone)
                }
                .padding(.horizontal, type.padding)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: symbol).font(.system(size: type.icon)).foregroundStyle(tone == .rest ? TileTone.rest.secondary : tint)
                    Spacer(minLength: 4)
                    TileCaption(name: tile.label ?? scene.name, state: meta, type: type, ink: tone)
                }
                .padding(type.padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .foregroundStyle(tone.primary)
        .tileSurface(tone)
        .tileGesture(onTap: run, onHold: nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Run \(scene.name)")
        .task(id: status) {
            guard status != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            withAnimation { status = nil }
        }
    }

    private func run() {
        guard !running else { return }
        Haptics.tap()
        withAnimation(Tiles.spring) { running = true }
        Task {
            do {
                let result = try await store.run(scene)
                status = result.failed.isEmpty ? "Done" : "\(result.failed.map(\.name).joined(separator: ", ")) did not respond"
                result.failed.isEmpty ? Haptics.success() : Haptics.error()
            } catch {
                Haptics.error()
                status = error.localizedDescription
            }
            withAnimation(Tiles.spring) { running = false }
        }
    }
}

/// A tile the app cannot draw yet, or one whose device is gone: its name, quietly, so the layout keeps its shape.
struct PlaceholderTile: View {
    let tile: Tile
    let device: Device?

    private var title: String { tile.label ?? device?.name ?? Self.title(tile.kind) }

    static func title(_ kind: String) -> String {
        DashboardLayout.widgets.first { $0.kind == kind }?.label ?? labels[kind] ?? kind.replacingOccurrences(of: "_", with: " ").capitalized
    }
    private var symbol: String {
        if let device { return TileIcons.symbol(tile.icon ?? TileIcons.defaultStyle(device).icon) }
        return TileIcons.symbol(tile.icon ?? Self.icons[tile.kind] ?? "house")
    }

    private static let labels = ["media_player": "Music", "people": "Who's home", "binary_sensor": "Sensor", "todo": "Shopping list"]
    private static let icons = [
        "weather": "sun", "calendar": "calendar", "reminders": "list-checks", "clock": "clock", "bins": "trash", "medications": "pill",
        "countdown": "hourglass", "notes": "sticky-note", "wifi": "wifi", "timers": "timer", "plants": "sprout", "packages": "package",
        "energy": "zap", "people": "users", "appliances": "washing-machine", "announce": "megaphone", "departures": "bus", "camera": "camera",
        "media_player": "music", "vacuum": "circle-dot", "alarm": "siren", "todo": "shopping-cart", "person": "user", "leak": "droplets",
    ]

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: tile.size.rows > 1 && tile.size.columns > 1 ? 30 : 22)).foregroundStyle(.secondary)
            Text(title).font(.system(size: 13, weight: .medium)).wordLines(title, 2).multilineTextAlignment(.center)
            if tile.size.columns > 1 {
                Text(device == nil && tile.link != nil ? "Not connected" : "Open Hearth on the web for this tile").font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(10)
        .tileSurface(.rest)
        .opacity(0.8)
        .accessibilityElement(children: .combine)
    }
}
