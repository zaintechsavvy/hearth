import SwiftUI

/// One line of Activity, reading like a sentence: "Garage door closed", by whom, and when.
struct ActivityRow: View {
    let entry: ActivityEntry
    let device: Device?
    var compact = false

    private static let categoryIcons = ["doors": "door.left.hand.open", "lights": "lightbulb", "sensors": "bell", "climate": "thermometer.medium", "household": "clock.arrow.circlepath", "automations": "point.3.filled.connected.trianglepath.dotted", "system": "cpu"]

    private var symbol: String {
        switch entry.what {
        case "unlocked": return "lock.open"
        case "locked", "jammed": return "lock"
        case "rang": return "bell.and.waves.left.and.right"
        default: break
        }
        if entry.what.contains("leak") || entry.what == "is dry again" { return "drop" }
        if entry.what.contains("smoke") { return "flame" }
        if let device { return TileIcons.symbol(TileIcons.defaultStyle(device).icon) }
        return Self.categoryIcons[entry.category] ?? "clock"
    }

    private var detail: String? {
        if let by = entry.by { return "by \(by)" }
        if let via = entry.via { return via.prefix(1).uppercased() + via.dropFirst() }
        return compact ? nil : entry.room
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: compact ? 13 : 15))
                .symbolVariant(entry.lit ? .fill : .none)
                .foregroundStyle(entry.lit ? Color.litBottom.mix(with: .orange, by: 0.2) : entry.tone == "alert" ? .red : .secondary)
                .frame(width: compact ? 26 : 32, height: compact ? 26 : 32)
                .background(Circle().fill(entry.lit ? Color.litBottom.opacity(0.18) : Color.primary.opacity(0.07)))
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Text(entry.name).fontWeight(.medium)) \(Text(entry.what).foregroundStyle(.secondary))")
                    .font(compact ? .footnote : .subheadline)
                    .lineLimit(compact ? 2 : 3)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            Text(compact ? RelativeTime.clock(entry.date) : entry.date.formatted(date: .omitted, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
