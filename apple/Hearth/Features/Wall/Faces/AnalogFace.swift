import SwiftUI

/// A round dial over the home's own wallpaper, dimmed: 12, 3, 6 and 9, a minute track, hands in the chosen colour, and the
/// day (and the weather, when there is a reading) set into the lower half. The accent, the hand colour picked in Settings
/// or ember when none is, marks only the seconds hand and the centre cap.
struct AnalogFace: View {
    let settings: WallSettings
    let night: Bool
    var note: String?
    @Environment(AppModel.self) private var app

    static let ember = OKLCH(0.74, 0.15, 52)

    var body: some View {
        let red = night && settings.nightRed
        let ink = red ? OKLCH(0.52, 0.14, 25).color : night ? OKLCH(0.62, 0.008, 260).color : WallPalette.pick(WallPalette.face, settings).color
        let accent = red ? OKLCH(0.6, 0.16, 25).color : night ? OKLCH(0.55, 0.06, 52).color : settings.handColor.map(Color.init(hex:)) ?? Self.ember.color
        let seconds = settings.secondHand

        ZStack {
            if night {
                OKLCH(0.06, 0.004, 260).color
            } else {
                Wallpaper(background: app.background, photo: app.photo)
                Color.black.opacity(0.42)
            }
            WallTimeline(smooth: seconds == .smooth) { date in
                Canvas { context, size in
                    let scale = min(size.width, size.height) * 0.88 / 1000
                    context.translateBy(x: size.width / 2, y: size.height / 2)
                    context.scaleBy(x: scale, y: scale)
                    Self.dial(&context, ink: ink, night: night)
                    let day = date.formatted(.dateTime.weekday(.abbreviated)).uppercased() + " " + date.formatted(.dateTime.day())
                    context.draw(Text(day).font(.system(size: 34, weight: .medium)).tracking(5).foregroundStyle(ink.opacity(0.62)), at: CGPoint(x: 0, y: 190))
                    if let note { context.draw(Text(note).font(.system(size: 28)).foregroundStyle(ink.opacity(0.5)), at: CGPoint(x: 0, y: 238)) }
                    Self.hands(&context, date: date, ink: ink, accent: accent, seconds: seconds, night: night)
                }
            }
        }
        .animation(WallMotion.night, value: night)
        .accessibilityElement()
        .accessibilityLabel("Clock")
    }

    /// The face in a 1000-point square around its centre: a soft disc, the minute track, and the four numerals.
    private static func dial(_ context: inout GraphicsContext, ink: Color, night: Bool) {
        let disc = Path(ellipseIn: CGRect(x: -490, y: -490, width: 980, height: 980))
        if !night { context.fill(disc, with: .color(.black.opacity(0.22))) }
        context.stroke(disc, with: .color(ink.opacity(0.1)), lineWidth: 2)
        for minute in 0..<60 where minute % 15 != 0 {
            let hour = minute % 5 == 0
            let angle = Double(minute) * .pi / 30
            let point = { (r: CGFloat) in CGPoint(x: sin(angle) * r, y: -cos(angle) * r) }
            var tick = Path()
            tick.move(to: point(hour ? 418 : 440))
            tick.addLine(to: point(458))
            context.stroke(tick, with: .color(ink.opacity(hour ? 0.6 : 0.24)), style: StrokeStyle(lineWidth: hour ? 7 : 3, lineCap: .round))
        }
        for (numeral, x, y) in [("12", 0.0, -372.0), ("3", 384.0, 0.0), ("6", 0.0, 376.0), ("9", -384.0, 0.0)] {
            context.draw(Text(numeral).font(.system(size: 124, weight: .light)).tracking(-4).foregroundStyle(ink), at: CGPoint(x: x, y: y))
        }
    }

    private static func hands(_ context: inout GraphicsContext, date: Date, ink: Color, accent: Color, seconds: WallSettings.SecondHand, night: Bool) {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let second = Double(parts.second ?? 0) + (seconds == .smooth ? Double(parts.nanosecond ?? 0) / 1e9 : 0)
        let minutes = Double(parts.minute ?? 0) + Double(parts.second ?? 0) / 60
        let hours = Double((parts.hour ?? 0) % 12) + minutes / 60
        context.drawLayer { layer in
            if !night { layer.addFilter(.shadow(color: .black.opacity(0.4), radius: 12, y: 5)) }
            func sweep(_ degrees: Double, _ from: CGFloat, _ to: CGFloat, _ width: CGFloat, _ color: Color) {
                let angle = degrees * .pi / 180
                let point = { (r: CGFloat) in CGPoint(x: sin(angle) * r, y: -cos(angle) * r) }
                var path = Path()
                path.move(to: point(from))
                path.addLine(to: point(to))
                layer.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            sweep(hours * 30, 0, 44, 9, ink)
            sweep(hours * 30, 44, 262, 26, ink)
            sweep(minutes * 6, 0, 44, 9, ink)
            sweep(minutes * 6, 44, 408, 17, ink)
            if seconds != .off { sweep(second * 6, -72, 438, 3.5, accent) }
            layer.fill(Path(ellipseIn: CGRect(x: -17, y: -17, width: 34, height: 34)), with: .color(accent))
            layer.fill(Path(ellipseIn: CGRect(x: -5, y: -5, width: 10, height: 10)), with: .color(.black.opacity(0.55)))
        }
    }
}
