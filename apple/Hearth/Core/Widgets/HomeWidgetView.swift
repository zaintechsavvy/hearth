import AppIntents
import SwiftUI
import WidgetKit

/// Favourite devices and scenes as tappable tiles: two on a small widget or in StandBy, four on a medium, eight on a large,
/// each wide enough that its name reads in full.
struct HomeWidgetView: View {
    let entry: WidgetEntry<[WidgetTile]>
    let family: WidgetFamily

    private var capacity: Int { family == .systemSmall ? 2 : family == .systemMedium ? 4 : 8 }
    private var columns: Int { family == .systemSmall ? 1 : 2 }

    var body: some View {
        Group {
            if let message = entry.message ?? (entry.content?.isEmpty != false ? "Add devices to your Hearth dashboard, or choose some in Edit Widget." : nil) {
                WidgetMessage(text: message)
            } else {
                let tiles = Array((entry.content ?? []).prefix(capacity))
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
        .widgetSurface()
        .environment(\.widgetDate, entry.date)
    }
}

struct WidgetTileButton: View {
    let tile: WidgetTile
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        switch tile.action {
        case .device(let device, let command, let sensitive):
            if sensitive {
                Button(intent: ConfirmedActionIntent(device: device, action: .init(command))) { face }.buttonStyle(.plain)
            } else {
                Button(intent: DeviceActionIntent(device: device, action: .init(command))) { face }.buttonStyle(.plain)
            }
        case .scene(let scene): Button(intent: SceneButtonIntent(scene: scene)) { face }.buttonStyle(.plain)
        case .none: face
        }
    }

    private var armed: Bool { tile.armedUntil != nil }
    private var lit: Bool { tile.active && mode == .fullColor }
    /// Dark presets, such as a lock's or a garage's, light up as the dashboard's bright surface instead of their colour.
    private var bright: Bool { lit && ["graphite", "blue", "violet", "rose"].contains(tile.color) }

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(spacing: 8) {
            Group {
                if let until = tile.armedUntil {
                    CountdownRing(until: until).frame(width: 18, height: 18).transition(.scale.combined(with: .opacity))
                } else {
                    Image(systemName: tile.symbol).symbolVariant(tile.active ? .fill : .none).contentTransition(.symbolEffect(.replace))
                }
            }
            .font(.subheadline)
            .frame(width: 20)
            .widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(tile.name).font(.caption.weight(.medium)).lineLimit(2).minimumScaleFactor(0.8)
                Text(armed ? "Tap to \(actionWord)" : tile.state)
                    .font(.caption2.weight(armed ? .semibold : .regular))
                    .opacity(armed ? 1 : 0.7)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.numericText())
                    .invalidatableContent()
            }
        }
        .foregroundStyle(armed && mode == .fullColor ? Color.white : bright ? Color.onInk : lit ? Color.litInk : Color.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            if armed {
                shape.fill(Color.orange.opacity(mode == .fullColor ? 1 : 0.35)).widgetAccentable()
            } else if bright {
                shape.fill(Color.white.opacity(0.94))
            } else if tile.active {
                shape.fill(mode == .fullColor
                           ? AnyShapeStyle(LinearGradient(colors: [Color.tile(tile.color).mix(with: .white, by: 0.35), Color.tile(tile.color)], startPoint: .top, endPoint: .bottom))
                           : AnyShapeStyle(Color.primary.opacity(0.28)))
                    .widgetAccentable()
            } else {
                shape.fill(Color.primary.opacity(scheme == .dark ? 0.1 : 0.06))
            }
        }
        .contentShape(shape)
        .animation(.smooth(duration: 0.4), value: armed)
        .animation(.smooth(duration: 0.4), value: tile.active)
    }

    private var actionWord: String {
        if case .device(_, let command, _) = tile.action { return command.actionWord.lowercased() }
        return "run"
    }
}
