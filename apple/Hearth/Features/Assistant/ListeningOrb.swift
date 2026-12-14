import SwiftUI

/// The mono voice ring from Voice Ring (libraries.dev, MIT): two loops of grey tube that lie almost face-on while it is
/// quiet and open into a turning, warping globe as `level` (0…1, read every frame) rises. Its 64-point tuning is drawn
/// at any `size`; one still frame under Reduce Motion.
struct ListeningOrb: View {
    var size: CGFloat = 24
    var level: () -> Double
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var voice = Follower()

    private static let side = 64.0
    private static let segments = 96
    private static let width = 3.6

    private static func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }

    private static func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = clamp01((x - e0) / (e1 - e0))
        return t * t * (3 - 2 * t)
    }

    private final class Follower {
        var clock = 0.0, t = 0.0, drive = 0.0, level = 0.0, heard = 0.0, soft = 0.0
        private var last: Date?

        private static func follow(_ prev: Double, _ target: Double, _ dt: Double, _ attack: Double, _ release: Double) -> Double {
            prev + (target - prev) * (1 - exp(-dt / (target > prev ? attack : release)))
        }

        func step(_ date: Date, _ raw: Double) {
            let dt = min(0.1, max(0, last.map { date.timeIntervalSince($0) } ?? 0))
            last = date
            let pace = 0.4 + 0.6 * min(1, heard * 2.5)
            clock += dt
            t += dt * 1.2 * pace
            level = raw
            heard = Self.follow(heard, level, dt, 0.35, 0.9)
            let breathed = level + (1 - level) * 0.1 * (0.5 + 0.5 * sin(2 * .pi * clock / 6))
            soft = Self.follow(soft, breathed, dt, 0.35, 0.9)
            drive += dt * 1.2 * (pace + 4 * level)
        }
    }

    private struct Loop {
        var points: [CGPoint]
        var depth: [Double]
    }

    private static func loops(t: Double, drive: Double, voice: Double) -> [Loop] {
        let half = side / 2
        let radius = half * 0.44 * (1 + 0.08 * voice)
        let lean = 0.22 + 0.75 * voice
        let bend = 0.12 + 0.88 * clamp01(voice * 1.85)
        let twist = 1.69 * bend, wobble = 0.31 * bend
        let u = drive * 2.1
        let calm = 1 - smoothstep(0.1, 0.5, voice)
        let sway = 0.18 * calm, swell = 0.05 * calm, drift = 0.03 * calm
        let cx = half + radius * drift * sin(0.9 * t + 0.6)
        let cy = half + radius * drift * sin(0.7 * t + 2.1)
        return (0..<2).map { k in
            let ph = Double(k) * 2.399
            let tip = lean * (1 + 0.25 * sin(0.17 * u + ph)) + sway * sin(1.3 * t + 1.3 * ph)
            let dir = Double(k) * .pi + 0.23 * u * (k == 1 ? -1 : 1) + 0.4 * sin(0.11 * u + ph)
            let nx = sin(tip) * cos(dir), ny = sin(tip) * sin(dir), nz = cos(tip)
            let ul = hypot(nx, nz) > 0 ? hypot(nx, nz) : 1
            let ux = nz / ul, uz = -nx / ul
            let vx = ny * uz, vy = nz * ux - nx * uz, vz = -ny * ux
            let b2 = 0.2 * twist * sin(0.29 * u + 1.3 + ph), p2 = 0.37 * u + ph
            let b3 = 0.07 * twist * sin(0.23 * u + 0.4 + ph), p3 = -0.31 * u + 2.1 + ph
            let a2 = 0.07 * wobble * sin(0.33 * u + 0.4 + ph), q2 = 0.41 * u + ph
            let a3 = 0.04 * wobble * sin(0.27 * u + 1 + ph), q3 = -0.35 * u + 0.8 + ph
            let a4 = 0.074 * voice, q4 = 0.5 * u + ph
            let s2 = swell * sin(1.1 * t + 0.7 + ph), r2 = 0.7 * t + ph
            let s3 = 0.6 * swell * sin(1.5 * t + 1.9 + ph), r3 = -0.5 * t + ph
            let rk = 1 - 0.035 * Double(k)
            var loop = Loop(points: [], depth: [])
            for i in 0..<segments {
                let th = Double(i) / Double(segments) * 2 * .pi
                let c = cos(th), s = sin(th)
                let r = rk * (1 + a2 * cos(2 * th + q2) + a3 * cos(3 * th + q3) + a4 * cos(4 * th + q4) + s2 * cos(2 * th + r2) + s3 * cos(3 * th + r3))
                let h = rk * (b2 * sin(2 * th + p2) + b3 * sin(3 * th + p3))
                loop.points.append(CGPoint(x: cx + ((ux * c + vx * s) * r + nx * h) * radius, y: cy - (vy * s * r + ny * h) * radius))
                loop.depth.append((uz * c + vz * s) * r + nz * h)
            }
            return loop
        }
    }

    /// Each loop is cut into short runs drawn far to near, each cutting a gap round itself first, so a crossing reads
    /// as the near tube passing over the far one.
    private static func draw(_ canvas: inout GraphicsContext, _ loops: [Loop], dark: Bool) {
        let run = 6
        var runs: [(loop: Int, from: Int, to: Int, z: Double)] = []
        for (l, loop) in loops.enumerated() {
            for start in stride(from: 0, to: segments, by: run) {
                let end = min(segments, start + run)
                let z = (start...end).reduce(0) { $0 + loop.depth[$1 % segments] } / Double(end - start + 1)
                runs.append((l, start - 1, end, z))
            }
        }
        let grey = Color(white: dark ? 0.58 : 0.4)
        let shine = Color.white.opacity(dark ? 0.15 : 0.1125)
        for r in runs.sorted(by: { $0.z < $1.z }) {
            var path = Path()
            for i in r.from...r.to {
                let p = loops[r.loop].points[(i + segments) % segments]
                if i == r.from { path.move(to: p) } else { path.addLine(to: p) }
            }
            var cut = canvas
            cut.blendMode = .destinationOut
            cut.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: width * 1.35, lineCap: .butt, lineJoin: .round))
            canvas.stroke(path, with: .color(grey), style: StrokeStyle(lineWidth: width, lineCap: .butt, lineJoin: .round))
            var highlight = canvas
            highlight.translateBy(x: -0.17 * width, y: -0.19 * width)
            highlight.stroke(path, with: .color(shine), style: StrokeStyle(lineWidth: width * 0.32, lineCap: .butt, lineJoin: .round))
        }
    }

    var body: some View {
        let dark = colorScheme == .dark
        TimelineView(.animation(paused: reduceMotion)) { context in
            let _ = reduceMotion ? () : voice.step(context.date, level())
            let loops = Self.loops(t: voice.t, drive: voice.drive, voice: reduceMotion ? 0 : voice.soft)
            Canvas { canvas, _ in
                canvas.scaleBy(x: size / Self.side, y: size / Self.side)
                Self.draw(&canvas, loops, dark: dark)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
