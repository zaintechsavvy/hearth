import SwiftUI

extension View {
    /// Draws a scene designed at `base` points scaled to whatever square it is given.
    func fitted(_ base: CGFloat) -> some View {
        GeometryReader { proxy in
            frame(width: base, height: base)
                .scaleEffect(min(proxy.size.width, proxy.size.height) / base)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

private let brass = LinearGradient(colors: [OKLCH(0.90, 0.10, 88).color, OKLCH(0.74, 0.13, 78).color, OKLCH(0.46, 0.09, 65).color], startPoint: .topLeading, endPoint: .bottomTrailing)
private let chrome = LinearGradient(stops: [.init(color: OKLCH(0.55, 0.01, 250).color, location: 0), .init(color: OKLCH(0.96, 0, 0).color, location: 0.2), .init(color: OKLCH(0.62, 0.01, 250).color, location: 0.5),
                                            .init(color: OKLCH(0.92, 0, 0).color, location: 0.8), .init(color: OKLCH(0.50, 0.01, 250).color, location: 1)], startPoint: .leading, endPoint: .trailing)
private let warmLight = OKLCH(0.88, 0.08, 80).color

/// A brass padlock: locking, its chrome shackle swings round and drops in and the key turns; unlocking, it lifts and swings open.
struct LockScene: View {
    let locked: Bool
    @State private var lift: CGFloat
    @State private var spin: Double
    @State private var key: Double

    init(locked: Bool) {
        self.locked = locked
        _lift = State(initialValue: locked ? -16 : 0)
        _spin = State(initialValue: locked ? -150 : 0)
        _key = State(initialValue: locked ? -90 : 0)
    }

    var body: some View {
        ZStack {
            Shackle()
                .stroke(chrome, style: StrokeStyle(lineWidth: 13, lineCap: .butt))
                .frame(width: 64, height: 58)
                .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0), anchor: UnitPoint(x: 1, y: 0.5), perspective: 0.5)
                .offset(y: -52 + lift)
            RoundedRectangle(cornerRadius: 16).fill(OKLCH(0.36, 0.07, 65).color).frame(width: 92, height: 74).offset(x: 6, y: 6)
            RoundedRectangle(cornerRadius: 16).fill(brass).frame(width: 92, height: 74)
            RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.25), lineWidth: 1).frame(width: 82, height: 64)
            Circle().fill(RadialGradient(colors: [OKLCH(0.92, 0, 0).color, OKLCH(0.55, 0.01, 250).color], center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 14)).frame(width: 26, height: 26).offset(y: 6)
            Capsule().fill(OKLCH(0.25, 0.01, 250).color).frame(width: 5, height: 18).rotationEffect(.degrees(key)).offset(y: 6)
        }
        .offset(y: 24)
        .fitted(170)
        .task {
            try? await Task.sleep(for: .seconds(flipDelay))
            if locked {
                withAnimation(.easeInOut(duration: 0.55)) { spin = 0 }
                withAnimation(.easeIn(duration: 0.22).delay(0.55)) { lift = 0 }
                withAnimation(.easeInOut(duration: 0.4).delay(0.8)) { key = 0 }
            } else {
                withAnimation(.easeInOut(duration: 0.4)) { key = -90 }
                withAnimation(.easeOut(duration: 0.3)) { lift = -16 }
                withAnimation(.easeInOut(duration: 0.6).delay(0.3)) { spin = -150 }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Shackle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.width / 2))
            path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + rect.width / 2), radius: rect.width / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
    }
}

/// A garage door that slides slowly up into its opening, or back down, as the light inside comes on or goes out.
struct GarageScene: View {
    let open: Bool
    @State private var raised: Bool
    @State private var lit: Bool

    init(open: Bool) {
        self.open = open
        _raised = State(initialValue: !open)
        _lit = State(initialValue: !open)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: 40, y: 196)); path.addLine(to: CGPoint(x: 200, y: 196)); path.addLine(to: CGPoint(x: 238, y: 220)); path.addLine(to: CGPoint(x: 2, y: 220)); path.closeSubpath()
            }
            .fill(OKLCH(0.22, 0.005, 250).color)
            Path { path in
                path.move(to: CGPoint(x: 8, y: 80)); path.addLine(to: CGPoint(x: 104, y: 34)); path.addQuadCurve(to: CGPoint(x: 136, y: 34), control: CGPoint(x: 120, y: 26))
                path.addLine(to: CGPoint(x: 232, y: 80)); path.addLine(to: CGPoint(x: 232, y: 196)); path.addLine(to: CGPoint(x: 8, y: 196)); path.closeSubpath()
            }
            .fill(LinearGradient(colors: [OKLCH(0.34, 0.01, 250).color, OKLCH(0.26, 0.01, 250).color], startPoint: .top, endPoint: .bottom))
            Path { path in
                for y in stride(from: 96.0, through: 176, by: 16) { path.move(to: CGPoint(x: 10, y: y)); path.addLine(to: CGPoint(x: 230, y: y)) }
            }
            .stroke(.white.opacity(0.05), lineWidth: 1)
            Path { path in
                path.move(to: CGPoint(x: 2, y: 86)); path.addLine(to: CGPoint(x: 103, y: 32)); path.addQuadCurve(to: CGPoint(x: 137, y: 32), control: CGPoint(x: 120, y: 23)); path.addLine(to: CGPoint(x: 238, y: 86))
            }
            .stroke(OKLCH(0.45, 0.01, 250).color, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            ZStack(alignment: .top) {
                LinearGradient(colors: [OKLCH(0.16, 0.01, 250).color, OKLCH(0.09, 0.01, 250).color], startPoint: .top, endPoint: .bottom)
                ZStack(alignment: .top) {
                    RadialGradient(colors: [warmLight.opacity(0.75), warmLight.opacity(0)], center: .top, startRadius: 0, endRadius: 150)
                    Capsule().fill(OKLCH(0.95, 0.05, 85).color).frame(width: 32, height: 3).padding(.top, 2)
                }
                .opacity(lit ? 1 : 0)
                Car().fill(OKLCH(0.2, 0.01, 250).color).frame(width: 96, height: 62).offset(y: 46)
                VStack(spacing: 2) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 2) {
                            ForEach(0..<4, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 1.5).fill(row == 0 ? OKLCH(0.55, 0.03, 230, 0.6).color : OKLCH(0.78, 0.005, 250).color)
                            }
                        }
                    }
                }
                .padding(3)
                .background(OKLCH(0.62, 0.005, 250).color)
                .offset(y: raised ? -106 : 0)
            }
            .frame(width: 160, height: 110)
            .clipped()
            .offset(x: 40, y: 86)
            Path { path in path.move(to: CGPoint(x: 40, y: 196)); path.addLine(to: CGPoint(x: 200, y: 196)); path.addLine(to: CGPoint(x: 232, y: 220)); path.addLine(to: CGPoint(x: 8, y: 220)); path.closeSubpath() }
                .fill(LinearGradient(colors: [warmLight.opacity(0.55), warmLight.opacity(0)], startPoint: .top, endPoint: .bottom))
                .opacity(lit ? 1 : 0)
            Rectangle().stroke(OKLCH(0.5, 0.01, 250).color, lineWidth: 3).frame(width: 160, height: 110).offset(x: 40, y: 86)
        }
        .frame(width: 240, height: 220)
        .fitted(240)
        .task {
            withAnimation(.timingCurve(0.42, 0, 0.2, 1, duration: 3.4).delay(0.3)) { raised = open }
            withAnimation(.easeInOut(duration: 0.8).delay(open ? 0.5 : 2.6)) { lit = open }
        }
        .accessibilityHidden(true)
    }
}

private struct Car: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 96, sy = rect.height / 62
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + (x - 72) * sx, y: rect.minY + (y - 132) * sy) }
        return Path { path in
            path.move(to: p(72, 194)); path.addLine(to: p(72, 168)); path.addCurve(to: p(86, 155), control1: p(72, 160), control2: p(78, 156))
            path.addLine(to: p(96, 138)); path.addCurve(to: p(110, 132), control1: p(99, 134), control2: p(104, 132)); path.addLine(to: p(130, 132))
            path.addCurve(to: p(144, 138), control1: p(136, 132), control2: p(141, 134)); path.addLine(to: p(154, 155))
            path.addCurve(to: p(168, 168), control1: p(162, 156), control2: p(168, 160)); path.addLine(to: p(168, 194)); path.closeSubpath()
        }
    }
}

/// A panelled door that swings open on its hinge, letting the light from inside spill out, or swings shut.
struct DoorScene: View {
    let open: Bool
    @State private var swung: Bool

    init(open: Bool) {
        self.open = open
        _swung = State(initialValue: !open)
    }

    var body: some View {
        ZStack {
            Rectangle().fill(OKLCH(0.3, 0.01, 250).color).frame(width: 128, height: 208)
            Rectangle().fill(warmLight).frame(width: 112, height: 196).offset(y: 6).opacity(swung ? 0.9 : 0.05)
            Ellipse().fill(warmLight.opacity(swung ? 0.35 : 0)).frame(width: 220, height: 40).blur(radius: 14).offset(y: 112)
            ZStack {
                RoundedRectangle(cornerRadius: 2).fill(LinearGradient(colors: [OKLCH(0.52, 0.08, 45).color, OKLCH(0.38, 0.07, 40).color], startPoint: .leading, endPoint: .trailing))
                VStack(spacing: 10) {
                    ForEach(0..<2, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 2).stroke(.black.opacity(0.25), lineWidth: 2).frame(width: 78, height: 76)
                    }
                }
                Circle().fill(brass).frame(width: 10, height: 10).offset(x: 40, y: 8)
            }
            .frame(width: 112, height: 196)
            .rotation3DEffect(.degrees(swung ? -68 : 0), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.6)
            .offset(y: 6)
        }
        .fitted(240)
        .task { withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 1.6).delay(0.25)) { swung = open } }
        .accessibilityHidden(true)
    }
}

/// A sash window whose lower half slides up to let the air in, or back down.
struct WindowScene: View {
    let open: Bool
    @State private var raised: Bool

    init(open: Bool) {
        self.open = open
        _raised = State(initialValue: !open)
    }

    var body: some View {
        let glass = LinearGradient(colors: [OKLCH(0.55, 0.05, 230, 0.55).color, OKLCH(0.35, 0.04, 240, 0.5).color], startPoint: .topLeading, endPoint: .bottomTrailing)
        ZStack {
            Rectangle().fill(OKLCH(0.18, 0.02, 240).color).frame(width: 160, height: 210)
            VStack(spacing: 0) {
                Rectangle().fill(glass).overlay(Rectangle().stroke(OKLCH(0.85, 0, 0).color, lineWidth: 8)).frame(width: 160, height: 105)
                Spacer(minLength: 0)
            }
            Rectangle().fill(glass).overlay(Rectangle().stroke(OKLCH(0.92, 0, 0).color, lineWidth: 8))
                .frame(width: 152, height: 105)
                .offset(y: raised ? -10 : 52)
            Rectangle().stroke(OKLCH(0.75, 0, 0).color, lineWidth: 10).frame(width: 170, height: 220)
            Rectangle().fill(OKLCH(0.75, 0, 0).color).frame(width: 196, height: 12).offset(y: 116)
        }
        .fitted(240)
        .task { withAnimation(.timingCurve(0.42, 0, 0.2, 1, duration: 1.8).delay(0.25)) { raised = open } }
        .accessibilityHidden(true)
    }
}

/// A drop of water, falling again and again, with a ring spreading out under it.
struct LeakScene: View {
    var body: some View {
        SceneClock { t in
            let cycle = t.truncatingRemainder(dividingBy: 1.6) / 1.6
            ZStack {
                Ellipse().stroke(OKLCH(0.75, 0.1, 230).color, lineWidth: 2)
                    .frame(width: 60 + 120 * cycle, height: 12 + 24 * cycle)
                    .opacity(1 - cycle)
                    .offset(y: 82)
                Drop().stroke(OKLCH(0.8, 0.1, 230).color, style: StrokeStyle(lineWidth: 4, lineJoin: .round))
                    .frame(width: 36, height: 52)
                    .offset(y: -30 + 60 * min(1, cycle * 1.6))
                    .opacity(cycle < 0.62 ? 1 : 0)
            }
        }
        .fitted(200)
        .accessibilityHidden(true)
    }
}

private struct Drop: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - rect.width / 2), control1: CGPoint(x: rect.midX + rect.width * 0.25, y: rect.minY + rect.height * 0.25), control2: CGPoint(x: rect.maxX, y: rect.midY))
            path.addArc(center: CGPoint(x: rect.midX, y: rect.maxY - rect.width / 2), radius: rect.width / 2, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            path.addCurve(to: CGPoint(x: rect.midX, y: rect.minY), control1: CGPoint(x: rect.minX, y: rect.midY), control2: CGPoint(x: rect.midX - rect.width * 0.25, y: rect.minY + rect.height * 0.25))
        }
    }
}

/// The doorbell: a bell swinging as rings spread out from it.
struct BellScene: View {
    var body: some View {
        SceneClock { t in
            let ring = t.truncatingRemainder(dividingBy: 1.4) / 1.4
            ZStack {
                ForEach(0..<2, id: \.self) { wave in
                    let phase = (ring + Double(wave) * 0.5).truncatingRemainder(dividingBy: 1)
                    Circle().stroke(warmLight.opacity(0.5 * (1 - phase)), lineWidth: 3).frame(width: 110 + 120 * phase)
                }
                Image(systemName: "bell.fill")
                    .font(.system(size: 92))
                    .foregroundStyle(brass)
                    .rotationEffect(.degrees(sin(t * 14) * 16 * max(0.25, 1 - t.truncatingRemainder(dividingBy: 2.8) / 2.8)), anchor: .top)
            }
        }
        .fitted(240)
        .accessibilityHidden(true)
    }
}
