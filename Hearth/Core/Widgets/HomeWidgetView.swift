import AppIntents
import SwiftUI
import WidgetKit

/// Favourite devices and scenes as tappable tiles: four on a small widget or in StandBy, eight on a medium, twelve on a large.
struct HomeWidgetView: View {
    let entry: HomeWidgetEntry
    let family: WidgetFamily

    static func capacity(_ family: WidgetFamily) -> Int { family == .systemSmall ? 4 : family == .systemMedium ? 8 : 12 }

    private var columns: Int { family == .systemMedium ? 4 : family == .systemLarge ? 3 : 2 }

    var body: some View {
        Group {
            if let message = entry.message ?? (entry.tiles.isEmpty ? "Add devices to your Hearth dashboard to see them here." : nil) {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "house").font(.title3).widgetAccentable()
                    Spacer(minLength: 0)
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                let tiles = Array(entry.tiles.prefix(Self.capacity(family)))
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(0..<(Self.capacity(family) / columns), id: \.self) { row in
                        GridRow {
                            ForEach(0..<columns, id: \.self) { column in
                                let index = row * columns + column
                                if index < tiles.count { WidgetTileButton(tile: tiles[index], compact: family != .systemLarge) } else { Color.clear }
                            }
                        }
                    }
                }
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(hex: "#2b2622"), Color(hex: "#1b1917")], startPoint: .top, endPoint: .bottom)
        }
        .environment(\.colorScheme, .dark)
    }
}

struct WidgetTileButton: View {
    let tile: WidgetTile
    var compact = true

    var body: some View {
        switch tile.action {
        case .device(let device, let action): Button(intent: DeviceActionIntent(device: device, action: action)) { face }.buttonStyle(.plain)
        case .scene(let scene): Button(intent: SceneButtonIntent(scene: scene)) { face }.buttonStyle(.plain)
        case .none: face
        }
    }

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 16 : 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 2) {
            Image(systemName: tile.symbol)
                .font(compact ? .subheadline : .title3)
                .symbolVariant(tile.active ? .fill : .none)
                .widgetAccentable()
            Spacer(minLength: 0)
            Text(tile.name).font(.caption.weight(.medium)).lineLimit(1)
            Text(tile.state).font(.caption2).opacity(0.7).lineLimit(1)
        }
        .foregroundStyle(tile.active ? Color.litInk : .white)
        .padding(compact ? 8 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            if tile.active {
                shape.fill(LinearGradient(colors: [Color.tile(tile.color).mix(with: .white, by: 0.35), Color.tile(tile.color)], startPoint: .top, endPoint: .bottom))
                    .widgetAccentable()
            } else {
                shape.fill(.white.opacity(0.1))
            }
        }
        .contentShape(shape)
    }
}
