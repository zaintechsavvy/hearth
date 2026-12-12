import SwiftUI

/// The composing orb from Thinking Orbs (libraries.dev, MIT): a dotted ribbon undulating around a faint dotted sphere,
/// inked in greys that follow the colour scheme. Its 64-point tuning is drawn at any `size`; one still frame under
/// Reduce Motion.
struct ThinkingOrb: View {
    var size: CGFloat = 28
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Dot {
        var x: Double, y: Double, z: Double, r: Double, ink: Double, alpha: Double
    }

    private static let side = 64.0
    private static let speed = 2.34
    private static let radius = side / 2 * 0.78
    private static let dotScale = pow(side / 300, 0.6)
    private static let lanes = 12
    private static let segments = 44

    private static func project(_ x: Double, _ y: Double, _ z: Double) -> (x: Double, y: Double, z: Double) {
        (side / 2 + x, side / 2 - (y * cos(0.3) - z * sin(0.3)), y * sin(0.3) + z * cos(0.3))
    }

    private static let sphere: [Dot] = (0..<38).map { i in
        let y = 1 - 2 * (Double(i) + 0.5) / 38
        let ring = (1 - y * y).squareRoot()
        let angle = Double(i) * Double.pi * (3 - 5.0.squareRoot())
        let p = project(ring * cos(angle) * radius, y * radius, ring * sin(angle) * radius)
        return Dot(x: p.x, y: p.y, z: p.z, r: 0.8 * dotScale, ink: 0.78, alpha: 0.1 + 0.22 * (p.z / radius + 1) / 2)
    }

    private static func dots(at t: Double) -> [Dot] {
        var dots = sphere
        dots.reserveCapacity(sphere.count + lanes * segments)
        for lane in 0..<lanes {
            let centre = Double(lane) - Double(lanes - 1) / 2
            let edge = abs(centre) / (Double(lanes - 1) / 2)
            for segment in 0..<segments {
                let a = Double(segment) / Double(segments) * 2 * .pi
                let off = centre * 0.075 + 0.16 * sin(a * 3 - t * 1.7 + Double(lane) * 0.22) + 0.07 * sin(a * 5 + t * 1.1)
                let x = cos(a)
                let y = cos(0.55) * sin(a) - sin(0.55) * off
                let z = sin(0.55) * sin(a) + cos(0.55) * off
                let scale = radius / (x * x + y * y + z * z).squareRoot()
                let p = project(x * scale, y * scale, z * scale)
                let depth = (p.z / radius + 1) / 2
                dots.append(Dot(
                    x: p.x, y: p.y, z: p.z,
                    r: max(0.3, (0.935 + 1.445 * depth) * (1 - 0.25 * edge) * dotScale),
                    ink: 0.52 - 0.44 * depth + 0.18 * edge,
                    alpha: 0.4 + 0.6 * depth
                ))
            }
        }
        return dots.enumerated().sorted { $0.element.z != $1.element.z ? $0.element.z < $1.element.z : $0.offset < $1.offset }.map(\.element)
    }

    var body: some View {
        let dark = colorScheme == .dark
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = (reduceMotion ? 0.6 : context.date.timeIntervalSinceReferenceDate) * Self.speed
            Canvas { canvas, _ in
                canvas.scaleBy(x: size / Self.side, y: size / Self.side)
                for dot in Self.dots(at: t) {
                    let ink = min(1, max(0, dot.ink))
                    canvas.fill(
                        Path(ellipseIn: CGRect(x: dot.x - dot.r, y: dot.y - dot.r, width: dot.r * 2, height: dot.r * 2)),
                        with: .color(Color(white: dark ? 1 - ink : ink, opacity: dot.alpha))
                    )
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Thinking")
        .accessibilityAddTraits(.isImage)
    }
}
