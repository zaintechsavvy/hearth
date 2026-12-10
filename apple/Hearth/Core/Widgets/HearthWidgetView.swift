import SwiftUI
import WidgetKit

/// The Hearth widget: the chosen accessories as a mini dashboard whose grid follows how many there are and the size,
/// or on the Lock Screen one accessory, or two in the rectangle.
struct HearthWidgetView: View {
    let entry: WidgetEntry<[WidgetTile]>
    let family: WidgetFamily
    @Environment(\.widgetContentMargins) private var margins

    /// Apple's tighter widget margin for content grouped into shapes, which the system's smaller margins in StandBy undercut.
    private static let margin: CGFloat = 11
    private static let spacing: CGFloat = 6

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular, .accessoryRectangular, .accessoryInline:
                AccessoryWidgetView(tiles: entry.content ?? [], family: family)
            default:
                if let tiles = entry.content, !tiles.isEmpty, entry.message == nil {
                    grid(tiles).padding(min(Self.margin, margins.leading)).widgetSurface()
                } else {
                    WidgetMessage(text: entry.message ?? "Add devices to your Hearth dashboard, or choose some in Edit Widget.").padding(margins).widgetSurface()
                }
            }
        }
        .environment(\.widgetDate, entry.date)
    }

    private func grid(_ tiles: [WidgetTile]) -> some View {
        VStack(spacing: Self.spacing) {
            ForEach(Self.rows(tiles.count, family), id: \.lowerBound) { row in
                HStack(spacing: Self.spacing) {
                    ForEach(tiles[row]) { WidgetTileView(tile: $0) }
                }
            }
        }
    }

    /// One fills it; two stack in a small or large widget and sit side by side in a medium; three or four make two
    /// columns, a medium's five or six three. A short last row stretches its tiles across.
    static func rows(_ count: Int, _ family: WidgetFamily) -> [Range<Int>] {
        let columns = switch count {
        case ...1: 1
        case 2: family == .systemMedium ? 2 : 1
        default: family == .systemMedium && count > 4 ? 3 : 2
        }
        return stride(from: 0, to: count, by: columns).map { $0..<min(count, $0 + columns) }
    }
}

/// The Lock Screen's Hearth widget: a symbol and state in the circle, a line inline, and one or two rows in the rectangle.
private struct AccessoryWidgetView: View {
    let tiles: [WidgetTile]
    let family: WidgetFamily

    var body: some View {
        Group {
            if let first = tiles.first {
                switch family {
                case .accessoryInline: Label("\(first.name) \(first.stateLine.lowercased())", systemImage: first.symbol)
                case .accessoryCircular: TileButton(tile: first) { circle(first) }
                default:
                    if tiles.count > 1 {
                        VStack(spacing: 3) {
                            ForEach(tiles.prefix(2)) { tile in TileButton(tile: tile) { row(tile) } }
                        }
                    } else {
                        TileButton(tile: first) {
                            VStack(alignment: .leading, spacing: 1) {
                                Label(first.name, systemImage: first.symbol).font(.headline).lineLimit(1).widgetAccentable()
                                Text(first.stateLine).font(.body.weight(.medium)).lineLimit(2).contentTransition(.numericText()).invalidatableContent()
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }
                    }
                }
            } else {
                switch family {
                case .accessoryInline: Label("Hearth", systemImage: "house")
                case .accessoryCircular: ZStack { AccessoryWidgetBackground(); Image(systemName: "house").font(.title3) }
                default:
                    VStack(alignment: .leading) {
                        Label("Hearth", systemImage: "house").font(.headline)
                        Text("Choose one in Edit Widget.").font(.caption).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder private func circle(_ tile: WidgetTile) -> some View {
        if case .thermostat(let reading) = tile.style, let value = reading.target ?? reading.current {
            Gauge(value: min(max(value, reading.range.lowerBound), reading.range.upperBound), in: reading.range) {
                Image(systemName: reading.symbol)
            } currentValueLabel: {
                Text(Temperature.format(value)).contentTransition(.numericText(value: value))
            }
            .gaugeStyle(.accessoryCircular)
            .widgetAccentable()
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    if let until = tile.armedUntil {
                        CountdownRing(until: until).frame(width: 20, height: 20)
                    } else {
                        Image(systemName: tile.symbol).symbolVariant(tile.active ? .fill : .none).font(.title3).contentTransition(.symbolEffect(.replace))
                    }
                    Text(tile.armed ? "Tap again" : tile.state).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(5)
                .widgetAccentable()
            }
        }
    }

    private func row(_ tile: WidgetTile) -> some View {
        HStack(spacing: 6) {
            Image(systemName: tile.symbol).symbolVariant(tile.active ? .fill : .none).frame(width: 16).widgetAccentable()
            Text(tile.name).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Text(tile.armed ? "Tap again" : tile.stateLine).fontWeight(.semibold).lineLimit(1).fixedSize().contentTransition(.numericText()).invalidatableContent()
        }
        .font(.caption)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AccessoryWidgetBackground().clipShape(.rect(cornerRadius: 8, style: .continuous)))
    }
}
