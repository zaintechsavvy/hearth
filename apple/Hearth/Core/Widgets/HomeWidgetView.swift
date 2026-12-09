import AppIntents
import SwiftUI
import WidgetKit

/// Favourite devices and scenes as tappable tiles: two on a small widget or in StandBy, four on a medium, eight on a large,
/// each wide enough that its name reads in full.
struct HomeWidgetView: View {
    let entry: HomeWidgetEntry
    let family: WidgetFamily

    private var capacity: Int { family == .systemSmall ? 2 : family == .systemMedium ? 4 : 8 }
    private var columns: Int { family == .systemSmall ? 1 : 2 }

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
                let tiles = Array(entry.tiles.prefix(capacity))
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(0..<(capacity / columns), id: \.self) { row in
                        GridRow {
                            ForEach(0..<columns, id: \.self) { column in
                                let index = row * columns + column
                                if index < tiles.count { WidgetTileButton(tile: tiles[index]) } else { Color.clear }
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

    var body: some View {
        switch tile.action {
        case .device(let device, let action): Button(intent: DeviceActionIntent(device: device, action: action)) { face }.buttonStyle(.plain)
        case .scene(let scene): Button(intent: SceneButtonIntent(scene: scene)) { face }.buttonStyle(.plain)
        case .none: face
        }
    }

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(spacing: 8) {
            Image(systemName: tile.symbol)
                .font(.subheadline)
                .symbolVariant(tile.active ? .fill : .none)
                .frame(width: 20)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(tile.name).font(.caption.weight(.medium)).lineLimit(2).minimumScaleFactor(0.8)
                Text(tile.state).font(.caption2).opacity(0.7).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(tile.active ? Color.litInk : .white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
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
