import SwiftUI
import WidgetKit

/// What a widget shows: its content, or why it has none.
struct WidgetEntry<Content: Sendable>: TimelineEntry, Sendable {
    var date = Date()
    var content: Content?
    var message: String?

    static var signedOut: WidgetEntry { WidgetEntry(message: "Open Hearth to sign in.") }
}

/// The widgets' surface: warm paper in light, the dashboard's charcoal in dark, with an optional glow of colour.
struct WidgetSurface: View {
    var glow: Color?
    var from: UnitPoint = .top
    var lit: Color?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(colors: scheme == .dark ? [Color(hex: "#2b2622"), Color(hex: "#1b1917")] : [Color(hex: "#fffdfa"), Color(hex: "#f2ede6")], startPoint: .top, endPoint: .bottom)
            if let lit {
                LinearGradient(colors: [lit.mix(with: .white, by: 0.4), lit], startPoint: .top, endPoint: .bottom).transition(.opacity)
            }
            if let glow {
                RadialGradient(colors: [glow.opacity(scheme == .dark ? 0.42 : 0.3), .clear], center: from, startRadius: 0, endRadius: 240)
            }
        }
    }
}

extension View {
    func widgetSurface(glow: Color? = nil, from: UnitPoint = .top, lit: Color? = nil) -> some View {
        containerBackground(for: .widget) {
            WidgetSurface(glow: glow, from: from, lit: lit).animation(.smooth(duration: 0.6), value: glow).animation(.smooth(duration: 0.6), value: lit)
        }
    }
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

/// A widget's button for a device: a single tap, or two for anything that opens the home. The first of the two turns
/// it into "Tap to open" with a ring that counts down the seconds left, then it reverts.
struct DeviceActionButton: View {
    let device: DeviceItem
    let command: DeviceCommand
    let sensitive: Bool
    let armedUntil: Date?
    var tint: Color = .orange
    var height: CGFloat = 36

    @Environment(\.widgetRenderingMode) private var mode

    private var action: DeviceActionIntent.Action { .init(command) }
    private var armed: Bool { armedUntil != nil }

    var body: some View {
        Group {
            if sensitive {
                Button(intent: ConfirmedActionIntent(device: device, action: action)) { face }
            } else {
                Button(intent: DeviceActionIntent(device: device, action: action)) { face }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(armed ? "Tap again to \(command.actionWord.lowercased()) \(device.name)" : "\(command.actionWord) \(device.name)")
    }

    private var face: some View {
        HStack(spacing: 6) {
            if let armedUntil {
                CountdownRing(until: armedUntil).frame(width: 15, height: 15).transition(.scale.combined(with: .opacity))
                Text("Tap to \(command.actionWord.lowercased())").transition(.blurReplace)
            } else {
                Image(systemName: symbol).transition(.scale.combined(with: .opacity))
                Text(command.actionWord).transition(.blurReplace)
            }
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(armed && mode == .fullColor ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .frame(maxWidth: .infinity, minHeight: height)
        .background {
            Capsule().fill(armed ? AnyShapeStyle(tint.opacity(mode == .fullColor ? 1 : 0.35)) : AnyShapeStyle(Color.primary.opacity(0.09)))
                .widgetAccentable(armed)
        }
        .contentShape(Capsule())
        .animation(.smooth(duration: 0.35), value: armed)
    }

    private var symbol: String {
        switch command {
        case .lock(let locked): locked ? "lock.fill" : "lock.open.fill"
        case .cover(let action): action == "open" ? "arrow.up" : action == "stop" ? "stop.fill" : "arrow.down"
        default: "power"
        }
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

/// A round icon button, such as a thermostat's minus and plus or a player's skip.
struct WidgetIconLabel: View {
    let symbol: String
    var size: CGFloat = 32
    var prominent = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .frame(width: size, height: size)
            .background(Circle().fill(Color.primary.opacity(prominent ? 0.16 : 0.09)))
            .contentShape(Circle())
    }
}

extension Device {
    /// When the device last changed state, for "Open 12 min".
    var changedDate: Date? { base.changedAt.flatMap(ISO8601.parse) }
}
