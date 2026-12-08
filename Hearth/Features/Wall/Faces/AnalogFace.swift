import SwiftUI

/// Four large numerals that overlap at the middle, white hands over them, and the day in the corner, on the face colour.
struct AnalogFace: View {
    let settings: WallSettings
    let night: Bool
    var note: String?

    private struct Layout {
        var width: CGFloat, height: CGFloat, cx: CGFloat, cy: CGFloat
        var numerals: [(String, CGFloat, CGFloat)]
    }

    private static let landscape = Layout(width: 1400, height: 984, cx: 700, cy: 490, numerals: [("12", 690, 282), ("3", 990, 492), ("6", 684, 744), ("9", 408, 492)])
    private static let portrait = Layout(width: 984, height: 1400, cx: 492, cy: 700, numerals: [("12", 482, 380), ("3", 748, 702), ("6", 476, 1030), ("9", 232, 702)])

    var body: some View {
        let red = night && settings.nightRed
        let (fill, lightFill) = WallPalette.pick(WallPalette.face, settings)
        let face = night ? OKLCH(0.09, 0.004, 260).color : fill
        let ink = red ? OKLCH(0.40, 0.12, 25).color : night ? OKLCH(0.62, 0.01, 260, 0.7).color : lightFill ? OKLCH(0.18, 0.04, 255).color : OKLCH(0.95, 0.01, 255).color
        let hand = red ? OKLCH(0.58, 0.15, 25).color : night ? OKLCH(0.80, 0, 0, 0.8).color : settings.handColor.map(Color.init(hex:)) ?? OKLCH(0.99, 0, 0).color
        let seconds = settings.secondHand

        GeometryReader { proxy in
            let size = proxy.size
            let layout = size.width < size.height ? Self.portrait : Self.landscape
            ZStack(alignment: .bottomLeading) {
                face
                WallTimeline(smooth: seconds == .smooth) { date in
                    Canvas { context, size in
                        let scale = min(size.width / layout.width, size.height / layout.height)
                        context.translateBy(x: (size.width - layout.width * scale) / 2, y: (size.height - layout.height * scale) / 2)
                        context.scaleBy(x: scale, y: scale)
                        for (text, x, y) in layout.numerals {
                            context.draw(Text(text).font(.system(size: 500, weight: .regular)).tracking(-10).foregroundStyle(ink), at: CGPoint(x: x, y: y))
                        }
                        let parts = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
                        let second = Double(parts.second ?? 0) + (seconds == .smooth ? Double(parts.nanosecond ?? 0) / 1e9 : 0)
                        let minutes = Double(parts.minute ?? 0) + Double(parts.second ?? 0) / 60
                        let hours = Double((parts.hour ?? 0) % 12) + minutes / 60
                        let center = CGPoint(x: layout.cx, y: layout.cy)
                        func sweep(_ angle: Double, _ from: CGFloat, _ to: CGFloat, _ width: CGFloat) {
                            let radians = angle * .pi / 180
                            let point = { (r: CGFloat) in CGPoint(x: center.x + sin(radians) * r, y: center.y - cos(radians) * r) }
                            var path = Path()
                            path.move(to: point(from))
                            path.addLine(to: point(to))
                            context.stroke(path, with: .color(hand), style: StrokeStyle(lineWidth: width, lineCap: .round))
                        }
                        sweep(hours * 30, 0, 52, 8)
                        sweep(hours * 30, 52, 250, 34)
                        sweep(minutes * 6, 0, 52, 8)
                        sweep(minutes * 6, 52, 410, 30)
                        if seconds != .off { sweep(second * 6, -80, 460, 4) }
                        context.fill(Path(ellipseIn: CGRect(x: center.x - 16, y: center.y - 16, width: 32, height: 32)), with: .color(hand))
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    WallTimeline { date in Text(date.formatted(.dateTime.weekday(.abbreviated)).uppercased() + " " + date.formatted(.dateTime.day())) }
                    if let note { Text(note).font(.system(size: ClockWords.clamp(14, max(size.width, size.height) * 0.014, 20))).tracking(0) }
                }
                .font(.system(size: ClockWords.clamp(20, max(size.width, size.height) * 0.03, 44), weight: .medium))
                .tracking(1)
                .foregroundStyle(ink.mix(with: face, by: 0.3))
                .padding(.leading, ClockWords.clamp(28, size.width * 0.05, 72))
                .padding(.bottom, ClockWords.clamp(24, size.height * 0.05, 56))
            }
        }
        .animation(.easeInOut(duration: 1.2), value: night)
        .accessibilityElement()
        .accessibilityLabel("Clock")
    }
}
