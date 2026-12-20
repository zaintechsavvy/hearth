import SwiftUI
import UIKit

/// One line of Activity, reading like a sentence: "Garage door closed", by whom, and when. On a tile the row is a single
/// line of `tileHeight`: the icon on a small tinted disc, the change in secondary, and who and when on the right; on the
/// Activity page the icon stands alone and the line also says where and how.
struct ActivityRow: View {
    enum Style { case tile, page }

    let entry: ActivityEntry
    let device: Device?
    /// The icon picked on the device's tile, which the line wears instead of one for its device's kind.
    var tileIcon: String?
    var style = Style.page
    var showsIcon = true
    /// Two lines on a tile with room for few rows: the change, then who and where.
    var roomy = false
    /// Set for a line standing for several changes, which opens to list each.
    var expanded: Bool?
    @Environment(\.horizontalSizeClass) private var sizeClass

    static let tileHeight: CGFloat = 28
    static let roomyHeight: CGFloat = 38

    static func height(roomy: Bool) -> CGFloat { roomy ? roomyHeight : tileHeight }

    private static let categoryIcons = ["doors": "door.left.hand.open", "lights": "lightbulb", "sensors": "bell.and.waves.left.and.right", "climate": "thermometer.medium", "household": "clock.arrow.circlepath", "automations": "point.3.filled.connected.trianglepath.dotted", "system": "cpu"]

    private var symbol: String { Self.symbol(entry, device: device, tileIcon: tileIcon) }

    /// The line's icon: the one picked on its tile, else one for what happened or for its device's kind.
    static func symbol(_ entry: ActivityEntry, device: Device?, tileIcon: String?) -> String {
        if let tileIcon { return tileIcon == "lock" && entry.what == "unlocked" ? "lock.open" : TileIcons.symbol(tileIcon) }
        switch entry.what {
        case "unlocked": return "lock.open"
        case "locked", "jammed": return "lock"
        case "rang": return "bell.and.waves.left.and.right"
        default: break
        }
        if entry.what.contains("leak") || entry.what == "is dry again" { return "drop" }
        if entry.what.contains("smoke") { return "flame" }
        if let device { return TileIcons.symbol(TileIcons.defaultStyle(device).icon) }
        return categoryIcons[entry.category] ?? "clock"
    }

    private var tint: Color? {
        if entry.tone == "alert" { return .activityDanger }
        if entry.lit { return .activityLit }
        if entry.tone == "warning" { return .activityWarning }
        return nil
    }

    private var detail: String? {
        let parts = [entry.room, entry.by.map { "by \($0)" }, entry.place].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        switch style {
        case .tile: if roomy { roomyBody } else { tileBody }
        case .page: pageBody
        }
    }

    /// On a tile, times and who read a step larger on a regular-width screen and brighter than the system's secondary.
    private var detailFont: Font { .system(size: sizeClass == .regular ? 14 : 13) }
    private static let detailInk = Color.primary.opacity(0.72)

    private var tileBody: some View {
        HStack(spacing: 8) {
            if showsIcon { icon }
            line.frame(maxWidth: .infinity, alignment: .leading)
            Text([showsIcon ? entry.by : nil, RelativeTime.clock(entry.date)].compactMap(\.self).joined(separator: " · "))
                .font(detailFont)
                .foregroundStyle(Self.detailInk)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
        .frame(height: Self.tileHeight)
        .accessibilityElement(children: .combine)
    }

    /// The change and who and when, on two lines. When the change will not fit beside the name, the time moves up beside the
    /// name and the change takes the second line, with who did it while it fits.
    private var roomyBody: some View {
        let who = entry.by.map { "by \($0)" } ?? entry.place ?? entry.room
        let when = RelativeTime.clock(entry.date)
        return HStack(spacing: 10) {
            if showsIcon { icon }
            ViewThatFits(in: .horizontal) {
                roomyLines(line, nil, [who, when])
                roomyLines(name, when, [entry.what, who])
                roomyLines(name, when, [entry.what], fixed: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: Self.roomyHeight)
        .accessibilityElement(children: .combine)
    }

    private func roomyLines(_ first: some View, _ time: String?, _ detail: [String?], fixed: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                first.fixedSize(horizontal: fixed, vertical: false)
                if let time {
                    Spacer(minLength: 0)
                    Text(time).font(detailFont).foregroundStyle(Self.detailInk).monospacedDigit().fixedSize()
                }
            }
            Text(detail.compactMap(\.self).joined(separator: " · "))
                .font(detailFont)
                .foregroundStyle(Self.detailInk)
                .lineLimit(1)
                .minimumScaleFactor(fixed ? 1 : 0.8)
                .fixedSize(horizontal: fixed, vertical: false)
        }
    }

    private var name: some View {
        Text(entry.name).fontWeight(.medium).font(.system(size: 15.5)).lineLimit(1).minimumScaleFactor(0.85)
    }

    private var pageBody: some View {
        HStack(spacing: 12) {
            icon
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
            Text(entry.date.formatted(date: .omitted, time: .shortened))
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
            let side: CGFloat = roomy ? 32 : Self.tileHeight
            image
                .font(.system(size: roomy ? 15 : 13))
                .frame(width: side, height: side)
                .background(Circle().fill(tint?.opacity(0.2) ?? Color.gray.opacity(0.1)))
        case .page:
            image.font(.system(size: 15)).frame(width: 20)
        }
    }

    private var line: some View {
        let what = style == .tile ? Text(entry.what).foregroundStyle(Self.detailInk) : Text(entry.what)
        return Text("\(Text(entry.name).fontWeight(.medium)) \(what)")
            .font(style == .page ? .subheadline : .system(size: roomy ? 15.5 : 15))
            .lineLimit(style == .tile ? 1 : nil)
            .fixedSize(horizontal: false, vertical: style == .page)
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
