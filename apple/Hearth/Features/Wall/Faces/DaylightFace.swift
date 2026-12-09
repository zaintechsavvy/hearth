import SwiftUI

/// The day as a horizon across the screen: the sun on its arc from sunrise to sunset, below the horizon through the night,
/// with the time under the arch and sunrise and sunset in the lower corners.
struct DaylightFace: View {
    let settings: WallSettings
    let night: Bool
    let sun: SunTimes?

    private static func minuteOfDay(_ date: Date) -> Double {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return Double(parts.hour ?? 0) * 60 + Double(parts.minute ?? 0) + Double(parts.second ?? 0) / 60
    }

    /// 0 to 1 across the day while the sun is up, and across the night while it is down, with the minutes until it next sets or rises.
    private static func progress(_ now: Date, rise: Date, set: Date) -> (up: Bool, progress: Double, left: Double) {
        let at = minuteOfDay(now), rise = minuteOfDay(rise), set = minuteOfDay(set)
        let night = 1440 - (set - rise)
        if at >= rise && at < set { return (true, (at - rise) / (set - rise), set - at) }
        let since = (at - set + 1440).truncatingRemainder(dividingBy: 1440)
        return (false, since / night, night - since)
    }

    /// Sunrise or sunset with its time, side by side, or the label over the time where the screen is narrow.
    private func moment(_ label: String, _ time: String, stacked: Bool, alignment: HorizontalAlignment) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: alignment, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            Text(label).fontWeight(.regular).opacity(0.58)
            Text(time)
        }
        .fixedSize()
    }

    private static func span(_ minutes: Double) -> String {
        let hours = Int(minutes / 60), mins = Int((minutes.truncatingRemainder(dividingBy: 60)).rounded())
        return hours > 0 ? "\(hours) h \(mins) min" : "\(mins) min"
    }

    var body: some View {
        let red = night && settings.nightRed
        let ink = red ? WallPalette.nightRed : WallPalette.pick(WallPalette.clock, settings).color
        let sunColor = red ? WallPalette.nightRed : OKLCH(0.86, 0.13, 78).color
        GeometryReader { proxy in
            let size = proxy.size
            WallTimeline { date in
                let portrait = size.width < size.height
                let h = size.height, w = size.width
                let horizon = h * (portrait ? 0.6 : 0.68)
                let cx = w / 2, rx = w * (portrait ? 0.4 : 0.41), ry = horizon - h * (portrait ? 0.2 : 0.12), below = h * 0.13
                let today = { (hour: Int) in Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: date) ?? date }
                let rise = sun.flatMap { ISO8601.parse($0.sunrise) } ?? today(6), set = sun.flatMap { ISO8601.parse($0.sunset) } ?? today(18)
                let position = Self.progress(date, rise: rise, set: set)
                let angle = Double.pi * position.progress
                let point = CGPoint(x: position.up ? cx - rx * cos(angle) : cx + rx * cos(angle), y: position.up ? horizon - ry * sin(angle) : horizon + below * sin(angle))
                let large = max(w, h)

                ZStack(alignment: .topLeading) {
                    if position.up && !red {
                        RadialGradient(colors: [OKLCH(0.80, 0.12, 70, 0.18).color, .clear], center: UnitPoint(x: point.x / w, y: point.y / h), startRadius: 0, endRadius: large * 0.38)
                    }
                    Canvas { context, _ in
                        func arc(_ up: Bool, to share: Double) -> Path {
                            var path = Path()
                            for step in 0...120 {
                                let t = Double.pi * share * Double(step) / 120
                                let p = CGPoint(x: up ? cx - rx * cos(t) : cx + rx * cos(t), y: up ? horizon - ry * sin(t) : horizon + below * sin(t))
                                if step == 0 { path.move(to: p) } else { path.addLine(to: p) }
                            }
                            return path
                        }
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: horizon))
                        line.addLine(to: CGPoint(x: w, y: horizon))
                        context.stroke(line, with: .color(ink.opacity(0.3)), lineWidth: 1.5)
                        let dashed = StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 10])
                        context.stroke(arc(true, to: 1), with: .color(ink.opacity(0.18)), style: dashed)
                        context.stroke(arc(false, to: 1), with: .color(ink.opacity(0.18)), style: dashed)
                        context.stroke(arc(position.up, to: position.progress), with: .color(position.up ? sunColor.mix(with: ink, by: 0.2) : ink.opacity(0.45)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        for x in [cx - rx, cx + rx] {
                            var end = Path()
                            end.move(to: CGPoint(x: x, y: horizon - 14))
                            end.addLine(to: CGPoint(x: x, y: horizon + 14))
                            context.stroke(end, with: .color(ink.opacity(0.45)), lineWidth: 2)
                        }
                        if position.up {
                            if !red { context.fill(Path(ellipseIn: CGRect(x: point.x - h * 0.07, y: point.y - h * 0.07, width: h * 0.14, height: h * 0.14)), with: .color(sunColor.opacity(0.14))) }
                            context.fill(Path(ellipseIn: CGRect(x: point.x - h * 0.026, y: point.y - h * 0.026, width: h * 0.052, height: h * 0.052)), with: .color(sunColor))
                        } else {
                            context.stroke(Path(ellipseIn: CGRect(x: point.x - h * 0.018, y: point.y - h * 0.018, width: h * 0.036, height: h * 0.036)), with: .color(ink.opacity(0.7)), lineWidth: 3)
                        }
                    }
                    VStack(spacing: 4) {
                        Text(ClockWords.date(date)).font(.system(size: ClockWords.clamp(18, large * 0.024, 30), weight: .medium)).opacity(0.62)
                        DigitalTime(date: date, size: size, sizeOverride: min(w * 0.19, h * 0.26))
                    }
                    .frame(width: w)
                    .frame(height: horizon - h * 0.04, alignment: .bottom)
                    HStack(alignment: .firstTextBaseline) {
                        Group {
                            if sun != nil { moment("Sunrise", ClockWords.time(rise), stacked: w < 520, alignment: .leading) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(sun == nil ? "Set the home's location to follow the sun" : position.up ? "\(Self.span(position.left)) of daylight left" : "Sunrise in \(Self.span(position.left))")
                            .fontWeight(.regular).opacity(0.58).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                        Group {
                            if sun != nil { moment("Sunset", ClockWords.time(set), stacked: w < 520, alignment: .trailing) }
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .font(.system(size: ClockWords.clamp(16, large * 0.019, 24), weight: .medium))
                    .padding(.horizontal, w * 0.06)
                    .frame(width: w, height: h - h * 0.06, alignment: .bottom)
                }
                .foregroundStyle(ink)
            }
        }
    }
}
