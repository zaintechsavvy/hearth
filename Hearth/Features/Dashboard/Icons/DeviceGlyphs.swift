import SwiftUI

/// Points in a glyph's square, from 0 to 1 across and down.
private struct Unit {
    let rect: CGRect

    func callAsFunction(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
    func stroke(_ path: Path, _ line: CGFloat) -> Path { path.strokedPath(StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round)) }
}

/// A padlock whose shackle lifts out of its body over the first `lifted` of `open`, then swings round its right leg.
/// Unlocking springs it open; locking swings it back and drops it in. A hold lifts it partway first.
struct PadlockGlyph: View {
    nonisolated static let lifted = 0.4
    let unlocked: Bool
    let hold: Double
    let line: CGFloat
    @State private var latch: Double
    @Environment(\.symbolVariants) private var variants

    init(unlocked: Bool, hold: Double, line: CGFloat) {
        self.unlocked = unlocked
        self.hold = hold
        self.line = line
        _latch = State(initialValue: unlocked ? 1 : 0)
    }

    var body: some View {
        let open = max(latch, hold * Self.lifted)
        PadlockShape(open: open, line: line, filled: variants.contains(.fill)).fill()
        .onChange(of: unlocked) { _, unlocked in
            if unlocked {
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { latch = max(latch, hold * Self.lifted) }
                withAnimation(Motion.latch) { latch = 1 }
            } else {
                withAnimation(Motion.snappy) { latch = Self.lifted } completion: {
                    if latch == Self.lifted { withAnimation(Motion.click) { latch = 0 } }
                }
            }
        }
        .transaction(value: hold) { transaction in
            guard transaction.disablesAnimations else { return }
            transaction.disablesAnimations = false
            transaction.animation = Motion.gentle
        }
    }
}

/// How far a shackle has lifted and swung, each from 0 to 1, and how far the whole lock has slid left to make room.
private func padlockPose(_ open: Double) -> (lift: Double, swing: Double, shift: Double) {
    let lifted = PadlockGlyph.lifted, swing = max(0, (open - lifted) / (1 - lifted))
    return (min(1, open / lifted), swing, -0.1 * min(1, swing))
}

private struct PadlockShape: Shape {
    var open: Double
    let line: CGFloat
    let filled: Bool
    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let u = Unit(rect: rect), pose = padlockPose(open)
        let left = 0.32 + pose.shift, right = 0.68 + pose.shift, top = 0.12 - 0.1 * pose.lift, radius = 0.18, base = 0.42
        var shackle = Path()
        shackle.move(to: u(left, base - 0.12 * max(0, pose.lift)))
        shackle.addLine(to: u(left, top + radius))
        shackle.addArc(center: u(0.5 + pose.shift, top + radius), radius: radius * rect.width, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        shackle.addLine(to: u(right, base))
        let pivot = u(right, 0).x
        let swing = CGAffineTransform(translationX: pivot, y: 0).scaledBy(x: cos(pose.swing * .pi * 5 / 6), y: 1).translatedBy(x: -pivot, y: 0)
        let body = Path(roundedRect: CGRect(origin: u(0.2 + pose.shift, 0.42), size: CGSize(width: rect.width * 0.6, height: rect.height * 0.46)), cornerRadius: rect.width * 0.11, style: .continuous)
        let hole = Path(ellipseIn: CGRect(origin: u(0.445 + pose.shift, 0.565), size: CGSize(width: rect.width * 0.11, height: rect.width * 0.11)))
            .union(Path(roundedRect: CGRect(origin: u(0.475 + pose.shift, 0.6), size: CGSize(width: rect.width * 0.05, height: rect.height * 0.14)), cornerRadius: rect.width * 0.025))
        let lock = u.stroke(shackle.applying(swing), line).union(filled ? body : u.stroke(body, line))
        return filled ? lock.subtracting(hole) : lock.union(hole)
    }
}

/// A garage seen from the street: its door's panels roll up into the housing above the opening as `open` goes to 1.
struct GarageShape: Shape {
    var open: Double
    let line: CGFloat

    func path(in rect: CGRect) -> Path {
        let u = Unit(rect: rect)
        var frame = Path()
        frame.move(to: u(0.1, 0.9)); frame.addLine(to: u(0.1, 0.4)); frame.addLine(to: u(0.5, 0.12)); frame.addLine(to: u(0.9, 0.4)); frame.addLine(to: u(0.9, 0.9))
        frame.move(to: u(0.27, 0.9)); frame.addLine(to: u(0.27, 0.5)); frame.addLine(to: u(0.73, 0.5)); frame.addLine(to: u(0.73, 0.9))
        var path = u.stroke(frame, line)
        let header = 0.5 + line / rect.height / 2, top = header + 0.03, gap = 0.04, panel = (0.9 - top - 2 * gap) / 3
        let rise = open * (0.9 - header)
        let opening = CGRect(origin: u(0.3, header + 0.012), size: CGSize(width: rect.width * 0.4, height: rect.height))
        for row in 0..<3 {
            let y = top + Double(row) * (panel + gap) - rise
            let slat = CGRect(origin: u(0.34, y), size: CGSize(width: rect.width * 0.32, height: rect.height * panel)).intersection(opening)
            if !slat.isEmpty { path.addPath(Path(roundedRect: slat, cornerRadius: min(slat.height / 2, rect.width * 0.02))) }
        }
        return path
    }
}

/// Blinds under their headrail, whose slats draw up and close together as `open` goes to 1.
struct BlindsShape: Shape {
    var open: Double
    let line: CGFloat

    func path(in rect: CGRect) -> Path {
        let u = Unit(rect: rect)
        var slats = Path()
        for row in 0..<4 {
            let y = 0.33 - 0.03 * open + Double(row) * (0.18 - 0.095 * open)
            slats.move(to: u(0.2, y))
            slats.addLine(to: u(0.8, y))
        }
        var path = u.stroke(slats, line)
        path.addPath(Path(roundedRect: CGRect(origin: u(0.12, 0.1), size: CGSize(width: rect.width * 0.76, height: rect.height * 0.09)), cornerRadius: rect.width * 0.03))
        return path
    }
}

/// A door in its frame, swinging toward you on its left hinge as `open` goes to 1, with the dark of the doorway beside it.
struct DoorGlyph: View {
    let open: Double
    let line: CGFloat

    var body: some View {
        ZStack {
            DoorShape(open: open, line: line, doorway: true).fill(.tertiary)
            DoorShape(open: open, line: line, doorway: false).fill()
        }
    }
}

private struct DoorShape: Shape {
    let open: Double
    let line: CGFloat
    let doorway: Bool

    func path(in rect: CGRect) -> Path {
        let u = Unit(rect: rect), angle = open * .pi * 0.36
        let edge = 0.24 + 0.52 * cos(angle), flare = 0.06 * sin(angle)
        var outline = Path(CGRect(origin: u(0.24, 0.1), size: CGSize(width: rect.width * 0.52, height: rect.height * 0.8)))
        outline.addLines([u(0.24, 0.1), u(edge, 0.1 - flare), u(edge, 0.9 + flare), u(0.24, 0.9)])
        outline.closeSubpath()
        var path = u.stroke(outline, line)
        let knob = rect.width * 0.08
        path.addEllipse(in: CGRect(origin: u(0.24 + 0.42 * cos(angle), 0.52), size: CGSize(width: knob, height: knob)).offsetBy(dx: -knob / 2, dy: -knob / 2))
        return doorway ? Path { $0.addLines([u(edge, 0.1), u(0.76, 0.1), u(0.76, 0.9), u(edge, 0.9)]) }.subtracting(path) : path
    }
}

/// A fan's three blades, which spin up toward a rate set by `speed` (0 to 1) and coast down when it drops to 0. It redraws
/// only while turning.
struct FanGlyph: View {
    let speed: Double
    let line: CGFloat
    @State private var spin = Spin()
    @State private var coasting = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: speed == 0 && !coasting)) { context in
            FanShape(line: line).fill()
                .rotationEffect(.degrees(spin.angle(at: context.date, speed: speed)))
        }
        .onChange(of: speed == 0) { _, off in coasting = off }
        .task(id: coasting) {
            guard coasting else { return }
            try? await Task.sleep(for: .seconds(Spin.coast))
            if !Task.isCancelled { coasting = false }
        }
    }
}

@MainActor
private final class Spin {
    static let coast = 3.0
    private var angle = 0.0
    private var rate = 0.0
    private var last: Date?

    /// Steps the blades on to `date`, easing their rate, in degrees a second, toward the speed's.
    func angle(at date: Date, speed: Double) -> Double {
        let step = min(0.05, max(0, date.timeIntervalSince(last ?? date)))
        last = date
        let goal = speed > 0 ? 120 + 420 * speed : 0
        rate += (goal - rate) * (1 - exp(-step / (goal > rate ? 0.45 : 0.7)))
        angle = (angle + rate * step).truncatingRemainder(dividingBy: 360)
        return angle
    }
}

private struct FanShape: Shape {
    let line: CGFloat

    func path(in rect: CGRect) -> Path {
        let u = Unit(rect: rect)
        func polar(_ radius: Double, _ degrees: Double) -> CGPoint {
            u(0.5 + radius * cos(degrees * .pi / 180), 0.5 + radius * sin(degrees * .pi / 180))
        }
        var blades = Path()
        for blade in 0..<3 {
            let at = -90 + Double(blade) * 120
            blades.move(to: polar(0.13, at - 22))
            blades.addCurve(to: polar(0.44, at + 4), control1: polar(0.3, at - 32), control2: polar(0.47, at - 14))
            blades.addCurve(to: polar(0.13, at + 26), control1: polar(0.4, at + 28), control2: polar(0.22, at + 32))
            blades.closeSubpath()
        }
        blades.addEllipse(in: CGRect(origin: u(0.42, 0.42), size: CGSize(width: rect.width * 0.16, height: rect.height * 0.16)))
        return u.stroke(blades, line)
    }
}
