import SwiftUI

/// A rectangular dress dial shaped like the screen: a railroad minute track running off its edges, narrow upright Roman
/// numerals set along it, and sword hands that reach the track wherever it is, so the minute hand always meets its minute.
struct LuxuryFace: View {
    let settings: WallSettings
    let night: Bool

    var body: some View {
        let red = night && settings.nightRed
        let (base, light) = WallPalette.pick(WallPalette.dial, settings)
        let dial = red ? OKLCH(0.09, 0.01, 25).color : night ? base.mix(with: .black, by: 0.62, in: .perceptual) : base
        let ink = red ? OKLCH(0.55, 0.15, 25).color : night ? OKLCH(0.82, 0.01, 90).color : light ? OKLCH(0.22, 0.01, 250).color : OKLCH(0.94, 0.01, 90).color
        let hand = red ? OKLCH(0.55, 0.15, 25).color : settings.handColor.map(Color.init(hex:)) ?? (light ? OKLCH(0.38, 0.12, 262).color : OKLCH(0.92, 0.03, 85).color)
        let marks = night ? 0.55 : 1.0

        GeometryReader { proxy in
            let shape = Dial(width: 1000 * proxy.size.width / max(1, proxy.size.height))
            ZStack {
                OKLCH(0.06, 0.004, 250).color
                if night {
                    dial
                } else {
                    EllipticalGradient(stops: [
                        .init(color: dial.mix(with: .white, by: 0.16, in: .perceptual), location: 0),
                        .init(color: dial, location: 0.58),
                        .init(color: dial.mix(with: .black, by: 0.28, in: .perceptual), location: 1),
                    ], center: UnitPoint(x: 0.5, y: 0.38), endRadiusFraction: 1.4)
                    Brush().mask(RadialGradient(stops: [.init(color: .clear, location: 0.04), .init(color: .black, location: 0.3)], center: .center, startRadius: 0, endRadius: hypot(proxy.size.width, proxy.size.height) / 2))
                }
                Canvas { context, size in
                    context.scaleBy(x: size.height / 1000, y: size.height / 1000)
                    shape.drawMarks(&context, ink: ink)
                }
                .opacity(marks)
                WallTimeline(smooth: settings.secondHand == .smooth) { date in
                    Canvas { context, size in
                        context.scaleBy(x: size.height / 1000, y: size.height / 1000)
                        shape.drawHands(&context, date: date, hand: hand, seconds: settings.secondHand)
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 1.2), value: night)
        .accessibilityElement()
        .accessibilityLabel("Clock")
    }
}

/// The fine sunray brush across the dial, drawn once per size rather than every tick.
private struct Brush: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2), reach = hypot(size.width, size.height)
            var light = Path(), dark = Path()
            for step in 0..<720 {
                let from = Double(step) * 0.5 * .pi / 180, to = from + 0.5 * .pi / 180
                var wedge = Path()
                wedge.move(to: center)
                wedge.addLine(to: CGPoint(x: center.x + cos(from) * reach, y: center.y + sin(from) * reach))
                wedge.addLine(to: CGPoint(x: center.x + cos(to) * reach, y: center.y + sin(to) * reach))
                wedge.closeSubpath()
                if step.isMultiple(of: 2) { light.addPath(wedge) } else { dark.addPath(wedge) }
            }
            context.fill(light, with: .color(.white.opacity(0.04)))
            context.fill(dark, with: .color(.black.opacity(0.04)))
        }
        .allowsHitTesting(false)
    }
}

/// The dial's geometry in a 1000-high space as wide as the screen's aspect, ported from `luxury-face.tsx`.
private struct Dial {
    struct Point { var x: Double, y: Double, nx = 0.0, ny = 0.0 }

    static let h = 1000.0, inset = 50.0, numeral = 115.0, gap = 40.0, narrow = 0.78, tall = 1.16
    static let numerals = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
    static let glyph: [Character: Double] = ["I": 0.34, "V": 0.7, "X": 0.68]

    let width: Double
    var hx: Double { width / 2 - Self.inset }
    var hy: Double { Self.h / 2 - Self.inset }
    var r: Double { Self.h * 0.03 }
    var cx: Double { width / 2 }
    var cy: Double { Self.h / 2 }

    /// The point `share` of the way clockwise round the track from 12 by distance, with the outward normal there.
    func around(_ share: Double) -> Point {
        let a = hx - r, b = hy - r, arc = Double.pi * r / 2
        func corner(_ x: Double, _ y: Double, _ from: Double) -> (Double) -> Point {
            { t in
                let angle = (from + t * 90) * .pi / 180
                return Point(x: x + cos(angle) * r, y: y + sin(angle) * r, nx: cos(angle), ny: sin(angle))
            }
        }
        func line(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double, _ length: Double, _ nx: Double, _ ny: Double) -> (Double) -> Point {
            { t in Point(x: x + dx * t * length, y: y + dy * t * length, nx: nx, ny: ny) }
        }
        let pieces: [(Double, (Double) -> Point)] = [
            (a, line(0, -hy, 1, 0, a, 0, -1)), (arc, corner(a, -b, -90)), (2 * b, line(hx, -b, 0, 1, 2 * b, 1, 0)), (arc, corner(a, b, 0)),
            (2 * a, line(a, hy, -1, 0, 2 * a, 0, 1)), (arc, corner(-a, b, 90)), (2 * b, line(-hx, b, 0, -1, 2 * b, -1, 0)), (arc, corner(-a, -b, 180)),
            (a, line(-a, -hy, 1, 0, a, 0, -1)),
        ]
        var left = (share.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1) * pieces.reduce(0) { $0 + $1.0 }
        for (length, at) in pieces {
            if left <= length { return at(length > 0 ? left / length : 0) }
            left -= length
        }
        return pieces[0].1(0)
    }

    /// Where `hours` falls on the track, laid out like a Tank's dial rather than by angle, so the numerals spread along the long sides.
    func onTrack(_ hours: Double) -> Point {
        let a = hx - r, b = hy - r, arc = Double.pi * r / 2
        let corner = a + arc / 2, quarter = a + arc + b, side = quarter - corner
        let steps = hx >= hy ? [corner / 2, corner / 2, side, side, corner / 2, corner / 2] : [corner, side / 2, side / 2, side / 2, side / 2, corner]
        var h = (hours.truncatingRemainder(dividingBy: 12) + 12).truncatingRemainder(dividingBy: 12)
        var distance = h >= 6 ? 2 * quarter : 0
        h = h.truncatingRemainder(dividingBy: 6)
        for step in steps {
            if h <= 1 { return around((distance + h * step) / (4 * quarter)) }
            distance += step
            h -= 1
        }
        return around(0)
    }

    func bearing(_ point: Point) -> Double { atan2(point.x, -point.y) }

    func inside(_ point: Point, _ a: Double, _ b: Double) -> Double {
        min(abs(point.x) > 1e-6 ? (hx - Self.gap - a) / abs(point.x) : .infinity, abs(point.y) > 1e-6 ? (hy - Self.gap - b) / abs(point.y) : .infinity)
    }

    func drawMarks(_ context: inout GraphicsContext, ink: Color) {
        for minute in 0..<60 {
            let p = onTrack(Double(minute) / 5)
            var tick = Path()
            tick.move(to: CGPoint(x: cx + p.x, y: cy + p.y))
            tick.addLine(to: CGPoint(x: cx + p.x + p.nx * Self.inset * 2, y: cy + p.y + p.ny * Self.inset * 2))
            let hour = minute.isMultiple(of: 5)
            context.stroke(tick, with: .color(ink.opacity(hour ? 1 : 0.7)), lineWidth: hour ? 7 : 2)
        }
        let rail = CGRect(x: cx - hx, y: cy - hy, width: 2 * hx, height: 2 * hy)
        context.stroke(Path(roundedRect: rail, cornerRadius: r), with: .color(ink), lineWidth: 2.5)
        context.stroke(Path(roundedRect: rail.insetBy(dx: 12, dy: 12), cornerRadius: r - 12), with: .color(ink.opacity(0.5)), lineWidth: 1)
        for (hour, text) in Self.numerals.enumerated() {
            let p = onTrack(Double(hour))
            let half = text.reduce(0) { $0 + (Self.glyph[$1] ?? 0.5) } * Self.numeral * Self.narrow / 2
            let scale = inside(p, half, Self.numeral * 0.36 * Self.tall)
            var copy = context
            copy.translateBy(x: cx + p.x * scale, y: cy + p.y * scale)
            copy.scaleBy(x: Self.narrow, y: Self.tall)
            copy.draw(Text(text).font(.custom("Didot", size: Self.numeral)).foregroundStyle(ink), at: .zero)
        }
        context.draw(Text("HEARTH").font(.custom("Didot", size: Self.h * 0.026).weight(.medium)).tracking(Self.h * 0.026 * 0.42).foregroundStyle(ink.opacity(0.72)), at: CGPoint(x: cx, y: cy - Self.h * 0.2))
    }

    func drawHands(_ context: inout GraphicsContext, date: Date, hand: Color, seconds: WallSettings.SecondHand) {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let second = Double(parts.second ?? 0) + (seconds == .smooth ? Double(parts.nanosecond ?? 0) / 1e9 : 0)
        let minutes = Double(parts.minute ?? 0) + Double(parts.second ?? 0) / 60
        let hours = Double((parts.hour ?? 0) % 12) + minutes / 60
        let hourPoint = onTrack(hours), minutePoint = onTrack(minutes / 5), secondPoint = onTrack(second / 5)
        let hourLength = hypot(hourPoint.x, hourPoint.y) * inside(hourPoint, Self.numeral * 0.6, Self.numeral * 0.42) - Self.numeral * 0.55
        let minuteLength = hypot(minutePoint.x, minutePoint.y) - 6
        let metal = Gradient(stops: [
            .init(color: hand.mix(with: .white, by: 0.3, in: .perceptual), location: 0), .init(color: hand, location: 0.5),
            .init(color: hand.mix(with: .black, by: 0.22, in: .perceptual), location: 0.5), .init(color: hand.mix(with: .black, by: 0.1, in: .perceptual), location: 1),
        ])

        func turned(_ angle: Double) -> GraphicsContext {
            var copy = context
            copy.translateBy(x: cx, y: cy)
            copy.rotate(by: .radians(angle))
            return copy
        }
        func sword(_ length: Double, _ width: Double, _ tail: Double, _ angle: Double) {
            var path = Path()
            path.move(to: CGPoint(x: -width / 2, y: tail))
            path.addLine(to: CGPoint(x: -width * 0.62, y: -length * 0.72))
            path.addLine(to: CGPoint(x: 0, y: -length))
            path.addLine(to: CGPoint(x: width * 0.62, y: -length * 0.72))
            path.addLine(to: CGPoint(x: width / 2, y: tail))
            path.closeSubpath()
            turned(angle).fill(path, with: .linearGradient(metal, startPoint: CGPoint(x: -width * 0.62, y: 0), endPoint: CGPoint(x: width * 0.62, y: 0)))
        }
        sword(hourLength, 30, 36, bearing(hourPoint))
        sword(minuteLength, 20, 44, bearing(minutePoint))
        if seconds != .off {
            let spin = turned(bearing(secondPoint))
            var line = Path()
            line.move(to: CGPoint(x: 0, y: 80))
            line.addLine(to: CGPoint(x: 0, y: -hypot(secondPoint.x, secondPoint.y) + 8))
            spin.stroke(line, with: .color(hand), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            spin.fill(Path(ellipseIn: CGRect(x: -11, y: 51, width: 22, height: 22)), with: .color(hand))
            spin.fill(Path(ellipseIn: CGRect(x: -9, y: -9, width: 18, height: 18)), with: .color(hand))
        }
        context.fill(Path(ellipseIn: CGRect(x: cx - 16, y: cy - 16, width: 32, height: 32)), with: .linearGradient(metal, startPoint: CGPoint(x: cx - 16, y: cy), endPoint: CGPoint(x: cx + 16, y: cy)))
        context.fill(Path(ellipseIn: CGRect(x: cx - 5, y: cy - 5, width: 10, height: 10)), with: .color(hand.mix(with: .black, by: 0.4, in: .perceptual)))
    }
}
