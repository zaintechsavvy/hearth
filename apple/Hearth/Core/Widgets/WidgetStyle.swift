import SwiftUI
import WidgetKit

/// What a widget shows: its content, or why it has none.
struct WidgetEntry<Content: Sendable>: TimelineEntry, Sendable {
    var date = Date()
    var content: Content?
    var message: String?

    static var signedOut: WidgetEntry { WidgetEntry(message: "Open Hearth to sign in.") }
}

/// The widgets' surface: warm paper in light, the dashboard's charcoal in dark.
struct WidgetSurface: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(colors: scheme == .dark ? [Color(hex: "#2b2622"), Color(hex: "#1b1917")] : [Color(hex: "#fffdfa"), Color(hex: "#f2ede6")], startPoint: .top, endPoint: .bottom)
    }
}

extension View {
    func widgetSurface() -> some View { containerBackground(for: .widget) { WidgetSurface() } }
}

/// Why a widget has nothing to show, with a symbol, in place of its content.
struct WidgetMessage: View {
    let text: String
    var symbol = "house"

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.secondary).widgetAccentable()
            Spacer(minLength: 0)
            Text(text).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// The seconds left to confirm, as a ring that empties. Widgets cannot run an animation of their own, so the timeline
/// has an entry each second while a button is armed, and the ring eases from one to the next.
struct CountdownRing: View {
    let until: Date
    @Environment(\.widgetDate) private var now

    var body: some View {
        let left = min(1, max(0, until.timeIntervalSince(now) / ArmedAction.window))
        ZStack {
            Circle().stroke(.white.opacity(0.35), lineWidth: 2.5)
            Circle().trim(from: 0, to: left).rotation(.degrees(-90)).stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        .padding(1.25)
        .animation(.linear(duration: 1), value: left)
    }
}

extension EnvironmentValues {
    /// The date of the timeline entry being drawn.
    @Entry var widgetDate = Date()
}

extension Device {
    /// When the device last changed state, for "Open 12 min".
    var changedDate: Date? { base.changedAt.flatMap(ISO8601.parse) }
}
