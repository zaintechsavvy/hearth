import SwiftUI
import WidgetKit

/// The latest events in the home: three on a medium widget, five on a large one.
struct ActivityWidgetView: View {
    let entry: WidgetEntry<[ActivityEntry]>
    let family: WidgetFamily

    var body: some View {
        Group {
            if let entries = entry.content.map(ActivityGrouping.group), !entries.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Activity", systemImage: "clock.arrow.circlepath").font(.caption.weight(.semibold)).foregroundStyle(.secondary).widgetAccentable()
                    ForEach(entries.prefix(family == .systemLarge ? 5 : 3)) { ActivityLine(entry: $0, large: family == .systemLarge).frame(maxHeight: .infinity) }
                    if entries.count < (family == .systemLarge ? 5 : 3) { Spacer(minLength: 0) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                WidgetMessage(text: entry.message ?? "Nothing has happened yet.", symbol: "clock.arrow.circlepath")
            }
        }
        .widgetSurface()
    }
}

private struct ActivityLine: View {
    let entry: ActivityEntry
    let large: Bool
    @Environment(\.widgetRenderingMode) private var mode

    private var symbol: String {
        switch entry.category {
        case "doors": entry.name.localizedCaseInsensitiveContains("garage") ? "door.garage.closed" : entry.what.contains("lock") ? "lock" : "door.left.hand.closed"
        case "climate": "thermometer.medium"
        case "lights": "lightbulb"
        case "people": "person"
        default: "circle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .symbolVariant(entry.lit ? .fill : .none)
                .font(.system(size: large ? 14 : 12, weight: .semibold))
                .foregroundStyle(entry.lit && mode == .fullColor ? Color.litInk : Color.primary)
                .frame(width: large ? 32 : 26, height: large ? 32 : 26)
                .background(Circle().fill(entry.lit && mode == .fullColor ? AnyShapeStyle(LinearGradient(colors: [.litTop, .litBottom], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.primary.opacity(0.09))))
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                Text("\(entry.name) \(entry.what)").font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .transition(.push(from: .top))
    }

    private var detail: String {
        let when = RelativeTime.string(entry.date)
        return [entry.by, entry.room, when].compactMap(\.self).joined(separator: " · ")
    }
}
