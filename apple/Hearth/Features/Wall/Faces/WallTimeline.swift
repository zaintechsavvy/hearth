import SwiftUI

/// Redraws a clock face once a second on the second, or every frame (capped at 30 a second) for a sweeping hand.
struct WallTimeline<Content: View>: View {
    var smooth = false
    @ViewBuilder var content: (Date) -> Content

    var body: some View {
        if smooth {
            TimelineView(.animation(minimumInterval: 1 / 30)) { content(WallClock.shifted($0.date)) }
        } else {
            TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.up)), by: 1)) { content(WallClock.shifted($0.date)) }
        }
    }
}

/// The parts of a clock face that read the time the way the person's region writes it.
enum ClockWords {
    static var twelveHour: Bool { DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? false }

    static func parts(_ date: Date) -> (hour: String, minute: String, period: String?) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0, minute = String(format: "%02d", parts.minute ?? 0)
        guard twelveHour else { return (String(format: "%02d", hour), minute, nil) }
        let formatter = DateFormatter()
        return (String(hour % 12 == 0 ? 12 : hour % 12), minute, hour < 12 ? formatter.amSymbol : formatter.pmSymbol)
    }

    static func date(_ date: Date) -> String { date.formatted(.dateTime.weekday(.wide).month(.wide).day()) }
    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    static func clamp(_ low: CGFloat, _ value: CGFloat, _ high: CGFloat) -> CGFloat { min(high, max(low, value)) }
}

/// The resting clock's digits: side by side or stacked, sized to the screen like the web's `DigitalTime`.
struct DigitalTime: View {
    let date: Date
    let size: CGSize
    var layout = WallSettings.DigitLayout.inline
    var scale = 1.0
    var sizeOverride: CGFloat?

    var body: some View {
        let (hour, minute, period) = ClockWords.parts(date)
        let room = size.width * 0.86
        if layout == .stacked {
            let digits = min((sizeOverride ?? ClockWords.clamp(120, size.height * 0.34, 400)) * scale, room / 1.25)
            VStack(spacing: -digits * 0.2) {
                line(hour.count == 1 ? "0" + hour : hour, digits, tracking: -0.04)
                line(minute, digits, tracking: -0.04)
                if let period {
                    Text(period).font(.system(size: digits * 0.09, weight: .medium)).tracking(digits * 0.09 * 0.08).opacity(0.55).padding(.top, digits * 0.25)
                }
            }
            .frame(maxWidth: room)
        } else {
            let digits = min((sizeOverride ?? ClockWords.clamp(96, size.width * 0.21, 280)) * scale, room / (period == nil ? 2.7 : 3.1))
            HStack(alignment: .firstTextBaseline, spacing: ClockWords.clamp(8, size.width * 0.012, 18)) {
                line("\(hour):\(minute)", digits, tracking: -0.055)
                if let period { Text(period).font(.system(size: digits * 0.17, weight: .medium)).fixedSize().opacity(0.55) }
            }
            .frame(maxWidth: room)
        }
    }

    /// Tracks every digit but the last: tracking also pulls in the last glyph's advance, and the numeric transition clips
    /// wide glyphs like 5 and 8 to that narrower frame.
    private func line(_ text: String, _ size: CGFloat, tracking: CGFloat) -> some View {
        var tracked = AttributedString(text)
        if let last = tracked.characters.indices.last { tracked[tracked.startIndex..<last].tracking = size * tracking }
        return Text(tracked)
            .font(.system(size: size, weight: .medium).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText())
    }
}
