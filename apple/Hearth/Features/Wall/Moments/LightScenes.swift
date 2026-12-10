import SwiftUI

/// A bulb hanging on its cord. Turning on, it drops in on a little swing and flickers to life; turning off, it flickers
/// out and sways to a stop. A coloured light glows its own colour; a white one glows warm. The canvas runs below the
/// scene's square so the halo fades out instead of meeting its edge.
struct BulbScene: View {
    let on: Bool
    let tint: Color?

    var body: some View {
        let glow = tint ?? OKLCH(0.82, 0.15, 86).color
        SceneClock { t in
            let s = t - flipDelay
            let lit = s < 0 ? (on ? 0 : 1) : keyframe(s, on ? 0.7 : 0.55, on ? [0, 0.9, 0.15, 1, 0.55, 1] : [1, 0.25, 0.8, 0.1, 0])
            let bloom = s < 0 ? (on ? 0 : 1) : keyframe(s, on ? 0.8 : 0.6, on ? [0, 0.8, 0.2, 1, 0.6, 1] : [1, 0.3, 0.7, 0.1, 0])
            let swing = keyframe(s, on ? 1.1 : 0.9, on ? [0, -14, 10, -6, 3, 0] : [0, 9, -6, 3, 0], easeOut: true)
            let drop = on ? keyframe(s, 1.1, [-6, 2, 0, 0, 0, 0], easeOut: true) : 0
            GeometryReader { proxy in
                Canvas { context, size in
                    let k = size.width / 48
                    context.translateBy(x: 0, y: size.width * 0.08 + drop * k)
                    context.translateBy(x: 24 * k, y: -6 * k)
                    context.rotate(by: .degrees(swing))
                    context.translateBy(x: -24 * k, y: 6 * k)
                    context.scaleBy(x: k, y: k)
                    var cord = Path()
                    cord.move(to: CGPoint(x: 24, y: -60))
                    cord.addLine(to: CGPoint(x: 24, y: 10))
                    context.stroke(cord, with: .color(OKLCH(0.32, 0, 0).color), lineWidth: 0.8)
                    let halo = Path(ellipseIn: CGRect(x: 4, y: 9, width: 40, height: 40))
                    context.fill(halo, with: .radialGradient(Gradient(colors: [glow.opacity(0.7 * lit), glow.opacity(0)]), center: CGPoint(x: 24, y: 29), startRadius: 0, endRadius: 20))
                    context.fill(Path(roundedRect: CGRect(x: 20, y: 10, width: 8, height: 7), cornerRadius: 1.5), with: .linearGradient(Gradient(colors: [OKLCH(0.72, 0.02, 80).color, OKLCH(0.45, 0.02, 80).color]), startPoint: CGPoint(x: 20, y: 0), endPoint: CGPoint(x: 28, y: 0)))
                    for y in [12.5, 15.0] {
                        var thread = Path()
                        thread.move(to: CGPoint(x: 20.5, y: y))
                        thread.addLine(to: CGPoint(x: 27.5, y: y))
                        context.stroke(thread, with: .color(.black.opacity(0.35)), lineWidth: 0.4)
                    }
                    var glass = Path()
                    glass.move(to: CGPoint(x: 20, y: 17))
                    glass.addCurve(to: CGPoint(x: 13, y: 30), control1: CGPoint(x: 20, y: 20), control2: CGPoint(x: 13, y: 23))
                    glass.addArc(center: CGPoint(x: 24, y: 30), radius: 11, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
                    glass.addCurve(to: CGPoint(x: 28, y: 17), control1: CGPoint(x: 35, y: 23), control2: CGPoint(x: 28, y: 20))
                    glass.closeSubpath()
                    let warm = glow.mix(with: .white, by: 0.55)
                    context.fill(glass, with: .radialGradient(Gradient(colors: [OKLCH(0.9, 0, 0, 0.22).color.mix(with: warm, by: lit), OKLCH(0.6, 0, 0, 0.14).color.mix(with: glow, by: lit * 0.9)]),
                                                         center: CGPoint(x: 21, y: 26), startRadius: 0, endRadius: 16))
                    context.stroke(glass, with: .color(.white.opacity(0.35 - lit * 0.15)), lineWidth: 0.5)
                    var wire = Path()
                    wire.move(to: CGPoint(x: 22, y: 18)); wire.addLine(to: CGPoint(x: 22.2, y: 27.5))
                    wire.move(to: CGPoint(x: 26, y: 18)); wire.addLine(to: CGPoint(x: 25.8, y: 27.5))
                    context.stroke(wire, with: .color(.white.opacity(0.3)), lineWidth: 0.35)
                    var filament = Path()
                    filament.move(to: CGPoint(x: 22.2, y: 27.5))
                    for step in 0..<4 { filament.addQuadCurve(to: CGPoint(x: 23.1 + Double(step) * 0.9, y: 27.5), control: CGPoint(x: 22.65 + Double(step) * 0.9, y: step.isMultiple(of: 2) ? 26.1 : 28.9)) }
                    context.stroke(filament, with: .color(warm.opacity(0.35 + 0.65 * lit)), lineWidth: 0.6)
                    var shine = context
                    shine.translateBy(x: 19.5, y: 26)
                    shine.rotate(by: .degrees(20))
                    shine.fill(Path(ellipseIn: CGRect(x: -2, y: -4, width: 4, height: 8)), with: .color(.white.opacity(0.28)))
                }
                .frame(width: proxy.size.width, height: proxy.size.width * 1.3)
            }
            .background {
                RadialGradient(colors: [glow.opacity(0.32), .clear], center: .center, startRadius: 0, endRadius: 520)
                    .frame(width: 1400, height: 1400)
                    .opacity(bloom)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A ceiling fan seen from below: its blades spin up to speed, or coast to a stop.
struct FanScene: View {
    let on: Bool
    private static let peak = 900.0, ramp = 2.6

    var body: some View {
        SceneClock { t in
            let s = max(0, t - flipDelay)
            let angle = on ? (s < Self.ramp ? Self.peak * s * s / (2 * Self.ramp) : Self.peak * (Self.ramp / 2 + s - Self.ramp))
                : (s < Self.ramp ? Self.peak * (s - s * s / (2 * Self.ramp)) : Self.peak * Self.ramp / 2)
            let speed = on ? min(1, s / Self.ramp) : max(0, 1 - s / Self.ramp)
            ZStack {
                Circle().fill(OKLCH(0.75, 0.05, 230, 0.10 * speed).color).blur(radius: 30)
                ZStack {
                    ForEach(0..<5, id: \.self) { blade in
                        Capsule()
                            .fill(LinearGradient(colors: [OKLCH(0.62, 0.04, 60).color, OKLCH(0.42, 0.04, 55).color], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 58, height: 150)
                            .offset(y: -100)
                            .rotationEffect(.degrees(Double(blade) * 72))
                    }
                }
                .rotationEffect(.degrees(angle))
                .blur(radius: speed * 3)
                Circle().fill(OKLCH(0.85, 0.12, 230, 0.12 * speed).color).frame(width: 330, height: 330).blur(radius: 12)
                Circle().fill(LinearGradient(colors: [OKLCH(0.85, 0.01, 250).color, OKLCH(0.5, 0.01, 250).color], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 74, height: 74)
                Circle().fill(OKLCH(0.35, 0.01, 250).color).frame(width: 18, height: 18)
            }
        }
        .fitted(340)
        .accessibilityHidden(true)
    }
}
