import SwiftUI
import UIKit

/// One line of Activity, reading like a sentence: "Garage door closed", by whom, and when. On a tile the icon sits on a
/// tinted disc and the change reads secondary, as the web's Activity tile draws it; on the Activity page the icon stands
/// alone and the line also says where and how.
struct ActivityRow: View {
    enum Style { case tile, page }

    let entry: ActivityEntry
    let device: Device?
    var style = Style.page
    var showsIcon = true
    /// Set for a line standing for several changes, which opens to list each.
    var expanded: Bool?

    private static let categoryIcons = ["doors": "door.left.hand.open", "lights": "lightbulb", "sensors": "bell.and.waves.left.and.right", "climate": "thermometer.medium", "household": "clock.arrow.circlepath", "automations": "point.3.filled.connected.trianglepath.dotted", "system": "cpu"]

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

    private var tint: Color? {
        if entry.tone == "alert" { return .activityDanger }
        if entry.lit { return .activityLit }
        if entry.tone == "warning" { return .activityWarning }
        return nil
    }

    private var detail: String? {
        switch style {
        case .tile:
            return entry.by.map { "by \($0)" } ?? entry.room
        case .page:
            let parts = [entry.room, entry.by.map { "by \($0)" }, entry.via].compactMap(\.self)
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    var body: some View {
        HStack(spacing: showsIcon ? 12 : 8) {
            if showsIcon { icon }
            VStack(alignment: .leading, spacing: 2) {
                if let expanded {
                    HStack(spacing: 4) {
                        line
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                } else {
                    line
                }
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(style == .tile ? RelativeTime.clock(entry.date) : entry.date.formatted(date: .omitted, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var icon: some View {
        let image = Image(systemName: symbol).foregroundStyle(tint ?? .secondary)
        switch style {
        case .tile:
            image
                .font(.system(size: 14))
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint?.opacity(0.2) ?? Color.gray.opacity(0.1)))
        case .page:
            image.font(.system(size: 15)).frame(width: 20)
        }
    }

    private var line: some View {
        let what = style == .tile ? Text(entry.what).foregroundStyle(.secondary) : Text(entry.what)
        return Text("\(Text(entry.name).fontWeight(.medium)) \(what)")
            .font(.subheadline)
            .lineLimit(style == .tile ? 2 : nil)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension Color {
    /// The web's `--lit-warm`, `--warning` and `--danger`: deeper on light glass, brighter on dark.
    static let activityLit = adaptive(light: "#da9500", dark: "#efbc3a")
    static let activityWarning = adaptive(light: "#b66400", dark: "#ffb90e")
    static let activityDanger = adaptive(light: "#cd1526", dark: "#ff736d")

    private static func adaptive(light: String, dark: String) -> Color {
        let light = UIColor(Color(hex: light)), dark = UIColor(Color(hex: dark))
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}
