import SwiftUI

/// A thermostat's setpoint on a 270° arc, cooler at the bottom left and warmer at the bottom right, as the web draws it:
/// ticks on whole degrees, the room's reading as a dot, and chevrons in the gap. The handle follows the finger and
/// settles on its step once let go.
struct ThermostatDial<Label: View>: View {
    var value: Double
    var current: Double?
    var min: Double
    var max: Double
    var step: Double
    /// The thermostat's colour now; nil when it is off, which leaves the arc unfilled.
    var tone: Color?
    /// Heating or cooling now: the ticks between the room and the setpoint light up as the way still to go.
    var active: Bool
    var disabled: Bool
    /// How long a finger rests before it turns the dial; a dial on the dashboard waits, so a swipe across it scrolls.
    var armDelay: Double = 0
    var onChange: (Double) -> Void
    var onCommit: (Double) -> Void
    @ViewBuilder var label: () -> Label
    @Environment(\.scrollLock) private var lock
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    /// Set once a touch on the arc has rested for `armDelay`, which holds the page still under it and keeps the
    /// dashboard's hold to edit away.
    @GestureState private var armed = false
    @State private var held: Double?
    @State private var last: Double?

    private let start = 135.0, sweep = 270.0

    private func fraction(_ value: Double) -> Double { Swift.max(0, Swift.min(1, (value - min) / Swift.max(0.001, max - min))) }

    private func snap(_ value: Double) -> Double {
        Swift.min(max, Swift.max(min, min + ((value - min) / step).rounded() * step))
    }

    private var ticks: [Double] {
        let every = [1.0, 2, 5, 10].first { (max - min) / $0 <= 12 } ?? 10
        return Array(stride(from: (min / every).rounded(.up) * every, through: max, by: every))
    }

    var body: some View {
        GeometryReader { proxy in
            let size = Swift.min(proxy.size.width, proxy.size.height)
            let line = Swift.max(7, Swift.min(16, size * 0.042))
            let radius = size * 0.433
            let shown = held ?? fraction(value)
            let tint = tone ?? Color.primary.opacity(0.3)
            ZStack {
                scale(radius: radius, line: line, tint: tint)
                Circle().trim(from: 0, to: 0.75)
                    .stroke(Color.primary.opacity(scheme == .dark ? 0.1 : 0.14), style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(start))
                    .frame(width: radius * 2, height: radius * 2)
                if let tone {
                    Circle().trim(from: 0, to: 0.75 * shown)
                        .stroke(AngularGradient(stops: [.init(color: tone.mix(with: .white, by: 0.4), location: 0.125), .init(color: tone, location: 0.875)],
                                                center: .center, startAngle: .degrees(-45), endAngle: .degrees(315)),
                                style: StrokeStyle(lineWidth: line, lineCap: .round))
                        .rotationEffect(.degrees(start))
                        .frame(width: radius * 2, height: radius * 2)
                }
                if let current, current >= min, current <= max {
                    Circle().fill(Color.primary)
                        .overlay(Circle().stroke(Color(uiColor: .systemBackground), lineWidth: Swift.max(1.5, size * 0.008)))
                        .frame(width: Swift.max(9, size * 0.04), height: Swift.max(9, size * 0.04))
                        .offset(x: radius)
                        .rotationEffect(.degrees(start + sweep * fraction(current)))
                }
                Circle().fill(disabled ? Color(white: 0.92) : Color(white: 0.99))
                    .overlay(Circle().stroke(tint, lineWidth: Swift.max(2, size * 0.01)))
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .frame(width: Swift.max(17, size * 0.071), height: Swift.max(17, size * 0.071))
                    .scaleEffect(held != nil && !reduce ? 1.3 : 1)
                    .offset(x: radius)
                    .rotationEffect(.degrees(start + sweep * shown))
                label().frame(width: size * 0.64, height: size * 0.56)
                buttons(size)
                    .frame(width: size, height: size, alignment: .bottom)
                    .padding(.bottom, size * 0.075)
                Color.clear
                    .contentShape(DialBand(radius: radius, width: Swift.max(56, size * 0.24), start: start, sweep: sweep))
                    .simultaneousGesture(turn(size: size))
            }
            .frame(width: size, height: size)
            .opacity(disabled ? 0.55 : 1)
            .onChange(of: armed) { _, armed in
                lock?.locked = armed
                lock?.dimming = armed
            }
            .animation(held == nil && !reduce ? .smooth(duration: 0.35) : nil, value: shown)
            .animation(reduce ? nil : .smooth(duration: 0.22), value: held != nil)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Target temperature")
        .accessibilityValue("\(Temperature.format(value)) degrees")
        .accessibilityAdjustableAction { direction in onCommit(snap(value + (direction == .increment ? step : -step))) }
    }

    private func scale(radius: CGFloat, line: CGFloat, tint: Color) -> some View {
        let lit = active ? current.map { (Swift.min($0, value), Swift.max($0, value)) } : nil
        let track = Color.primary.opacity(scheme == .dark ? 0.16 : 0.2)
        return Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for tick in ticks {
                let angle = Angle.degrees(start + sweep * fraction(tick)).radians
                let inner = radius - line * 2.4, outer = radius - line * 1.6
                var path = Path()
                path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
                let on = lit.map { tick >= $0.0 && tick <= $0.1 } ?? false
                context.stroke(path, with: .color(on ? tint : track), style: StrokeStyle(lineWidth: Swift.max(1.5, line * 0.2), lineCap: .round))
            }
        }
    }

    private func buttons(_ size: CGFloat) -> some View {
        HStack(spacing: size * 0.06) {
            chevron(-1, size)
            chevron(1, size)
        }
    }

    private func chevron(_ direction: Double, _ size: CGFloat) -> some View {
        let next = snap(value + direction * step)
        return Button {
            Haptics.tick()
            onCommit(next)
        } label: {
            Image(systemName: direction > 0 ? "chevron.up" : "chevron.down")
                .font(.system(size: Swift.min(26, size * 0.09), weight: .regular))
                .frame(width: Swift.min(48, Swift.max(36, size * 0.17)), height: Swift.min(48, Swift.max(36, size * 0.17)))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .disabled(disabled || next == value)
        .opacity(disabled || next == value ? 0.3 : 1)
        .accessibilityLabel(direction > 0 ? "Raise to \(Temperature.format(next))°" : "Lower to \(Temperature.format(next))°")
    }

    /// The angle of a point from the arc's start, clockwise, in 0..<360; past `sweep` is the gap.
    private func angle(_ point: CGPoint, _ center: CGPoint) -> Double {
        let degrees = Angle(radians: atan2(point.y - center.y, point.x - center.x)).degrees - start
        return (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Only the band round the arc takes a touch, so the gap's chevrons and the reading underneath keep theirs.
    private func turn(size: CGFloat) -> some Gesture {
        let center = CGPoint(x: size / 2, y: size / 2)
        return LongPressGesture(minimumDuration: armDelay, maximumDistance: 8)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .updating($armed) { gesture, armed, _ in
                if case .second(true, _) = gesture, !disabled { armed = true }
            }
            .onChanged { gesture in
                guard !disabled, case .second(true, let drag?) = gesture else { return }
                let at = angle(drag.location, center)
                let share = at <= sweep ? at / sweep : (held ?? fraction(value)) < 0.5 ? 0 : 1
                held = share
                let next = snap(min + (max - min) * share)
                let previous = last ?? value
                guard next != previous else { return }
                if next.rounded(.down) != previous.rounded(.down) || step >= 1 { Haptics.tick() }
                last = next
                onChange(next)
            }
            .onEnded { _ in
                if let last { onCommit(last) }
                last = nil
                held = nil
            }
    }
}

/// The arc's touch area: a thick band along it with round ends, which leaves the gap at the bottom and the middle open.
private struct DialBand: Shape {
    var radius: CGFloat
    var width: CGFloat
    var start: Double
    var sweep: Double

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: radius, startAngle: .degrees(start), endAngle: .degrees(start + sweep), clockwise: false)
        }
        .strokedPath(StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// The web's warm light from the top while heating and cool light from the bottom while cooling, and a brief pulse of
/// either when the target is raised or lowered.
struct ThermostatGlow: View {
    var heating: Bool
    var cooling: Bool
    var pulse: Color
    var pulsing: Double
    var resting = 0.42

    private static let warm = (Color(hex: "#ffa351"), Color(hex: "#ffc376"))
    private static let cool = (Color(hex: "#45a4f6"), Color(hex: "#7bd0f9"))

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                light(Self.warm, top: true, proxy.size).opacity(heating ? resting : 0)
                light(Self.cool, top: false, proxy.size).opacity(cooling ? resting : 0)
                light(pulse == .cool ? Self.cool : Self.warm, top: pulse != .cool, proxy.size).opacity(pulsing).blendMode(.plusLighter)
            }
        }
        .animation(.smooth(duration: 0.8), value: heating)
        .animation(.smooth(duration: 0.8), value: cooling)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func light(_ colors: (Color, Color), top: Bool, _ size: CGSize) -> some View {
        ZStack {
            Rectangle()
                .fill(EllipticalGradient(colors: [colors.0.opacity(0.95), colors.0.opacity(0)], center: .center, endRadiusFraction: 0.35))
                .frame(width: size.width * 2.2, height: size.height * 1.24)
                .position(x: size.width / 2, y: top ? -size.height * 0.06 : size.height * 1.06)
            Rectangle()
                .fill(EllipticalGradient(colors: [colors.1.opacity(0.8), colors.1.opacity(0)], center: .center, endRadiusFraction: 0.4))
                .frame(width: size.width * 1.2, height: size.height * 0.68)
                .position(x: size.width / 2, y: top ? 0 : size.height)
        }
    }
}

/// A thermostat's target while it is chosen: shown at once, sent after the taps or the drag pause, and the glow's pulse.
@MainActor
@Observable
final class ThermostatSetter {
    var draft: Double?
    var error: String?
    private(set) var pulse = Color.clear
    private(set) var pulsing = 0.0
    private var wait: Task<Void, Never>?

    var setting: Bool { wait != nil }

    func target(_ device: Entity<Thermostat>) -> Double? { draft ?? device.target }

    /// A value under the finger: shown, but not sent until the finger lifts.
    func preview(_ value: Double) {
        wait?.cancel()
        wait = nil
        draft = value
    }

    func nudge(_ direction: Double, _ device: Entity<Thermostat>, _ store: HomeStore, reduce: Bool) {
        guard let current = target(device) else { return }
        let next = Swift.min(device.max, Swift.max(device.min, ((current + direction * device.step) / device.step).rounded() * device.step))
        guard next != current else { return }
        Haptics.tick()
        set(next, device, store, reduce: reduce)
    }

    /// Waits for the taps or the drag to stop, then sends in a task of its own, so a newer change cancels only the wait
    /// and never a request already on its way.
    func set(_ value: Double, _ device: Entity<Thermostat>, _ store: HomeStore, reduce: Bool) {
        if let from = device.target, value != from, !reduce { flash(value > from ? 1 : -1) }
        draft = value
        wait?.cancel()
        wait = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            Task { await commit(value, device, store) }
        }
    }

    func send(_ command: DeviceCommand, _ device: Entity<Thermostat>, _ store: HomeStore) {
        Task {
            do { try await store.send(.thermostat(device), command); error = nil } catch { show(error) }
        }
    }

    private func commit(_ value: Double, _ device: Entity<Thermostat>, _ store: HomeStore) async {
        do {
            try await store.send(.thermostat(device), .targetTemperature(value))
            error = nil
        } catch {
            show(error)
        }
        guard draft == value else { return }
        wait = nil
        draft = nil
    }

    private func flash(_ direction: Double) {
        pulse = direction > 0 ? .warm : .cool
        withAnimation(.easeOut(duration: 0.18)) { pulsing = 1 }
        withAnimation(.easeOut(duration: 1.7).delay(0.18)) { pulsing = 0 }
    }

    private func show(_ error: Error) {
        guard !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
        Haptics.error()
        self.error = error.localizedDescription
    }
}
