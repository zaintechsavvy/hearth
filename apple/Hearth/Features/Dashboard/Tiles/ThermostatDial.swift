import SwiftUI

/// Ports `thermostat-dial`: the setpoint on a 270° arc, cooler at the bottom left and warmer at the bottom right, with
/// ticks on whole degrees, the room's reading as a dot, and chevrons in the gap. Every size is the web's share of its
/// 240-point drawing, so one dial serves every tile. The handle follows the finger and springs onto its step once let go.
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
    /// The colour the arc had before its tone changed, drawn under the new one as that sweeps along the arc, since easing
    /// heat's colour into cool's passes through grey. Turning off fades it instead.
    @State private var previous: Color?
    @State private var swept = 1.0

    private let start = 135.0, sweep = 270.0
    /// The web dial's spring, stiffness 420 and damping 40, which settles without overshooting.
    private let spring = Animation.interpolatingSpring(mass: 1, stiffness: 420, damping: 40)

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
            let unit = size / 240
            let radius = 104 * unit
            let shown = held ?? fraction(value)
            let tint = tone ?? Color(white: 0.5).opacity(0.3)
            ZStack {
                scale(radius: radius, unit: unit, tint: tint)
                Circle().trim(from: 0, to: 0.75)
                    .stroke(Color(white: scheme == .dark ? 1 : 0.5).opacity(scheme == .dark ? 0.1 : 0.14), style: StrokeStyle(lineWidth: 10 * unit, lineCap: .round))
                    .rotationEffect(.degrees(start))
                    .frame(width: radius * 2, height: radius * 2)
                if let previous { arc(shown, color: previous, radius: radius, unit: unit).opacity(tone == nil ? 1 - swept : 1).transition(.identity) }
                arc(shown * swept, color: tone ?? .clear, radius: radius, unit: unit).animation(nil, value: tone)
                if let current, current >= min, current <= max {
                    Circle().fill(ThermostatModes.ink)
                        .overlay(Circle().stroke(ThermostatModes.paper, lineWidth: 2 * unit))
                        .frame(width: 8 * unit, height: 8 * unit)
                        .offset(x: radius)
                        .rotationEffect(.degrees(start + sweep * fraction(current)))
                }
                Circle().fill(Color(white: disabled ? 0.92 : 0.99))
                    .overlay(Circle().stroke(tint, lineWidth: 2.5 * unit))
                    .shadow(color: .black.opacity(0.3), radius: 1 * unit, y: 1 * unit)
                    .frame(width: 17 * unit, height: 17 * unit)
                    .scaleEffect(held != nil && !reduce ? 1.3 : 1)
                    .animation(reduce ? nil : .timingCurve(0.2, 0, 0, 1, duration: 0.22), value: held != nil)
                    .offset(x: radius)
                    .rotationEffect(.degrees(start + sweep * shown))
                label()
                    .frame(width: size * 0.64, height: size * 0.56)
                    .offset(y: -size * 0.02)
                buttons(size)
                    .padding(.bottom, size * 0.05)
                    .frame(width: size, height: size, alignment: .bottom)
                Color.clear
                    .contentShape(DialBand(radius: radius, width: 44 * unit, start: start, sweep: sweep))
                    .simultaneousGesture(turn(size: size))
            }
            .frame(width: size, height: size)
            .animation(reduce ? nil : .timingCurve(0.2, 0, 0, 1, duration: 0.28), value: tone)
            .onChange(of: tone) { old, _ in
                guard !reduce else { return }
                previous = old
                swept = 0
                withAnimation(.timingCurve(0.2, 0, 0, 1, duration: 0.5)) { swept = 1 } completion: { previous = nil }
            }
            .animation(reduce ? nil : .timingCurve(0.2, 0, 0, 1, duration: 0.16), value: active)
            .onChange(of: armed) { _, armed in claim(armed) }
            .animation(held == nil && !reduce ? spring : nil, value: shown)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Target temperature")
        .accessibilityValue("\(Temperature.format(value)) degrees")
        .accessibilityAdjustableAction { direction in onCommit(snap(value + (direction == .increment ? step : -step))) }
    }

    private func arc(_ share: Double, color: Color, radius: CGFloat, unit: CGFloat) -> some View {
        Circle().trim(from: 0, to: Swift.max(0.0001, 0.75 * share))
            .stroke(color, style: StrokeStyle(lineWidth: 10 * unit, lineCap: .round))
            .rotationEffect(.degrees(start))
            .frame(width: radius * 2, height: radius * 2)
    }

    /// Ticks as shapes rather than one drawing, so a tick lighting up or the tone changing eases like the rest.
    private func scale(radius: CGFloat, unit: CGFloat, tint: Color) -> some View {
        let lit = active ? current.map { (Swift.min($0, value), Swift.max($0, value)) } : nil
        let track = Color(white: scheme == .dark ? 1 : 0.5).opacity(scheme == .dark ? 0.16 : 0.2)
        return ZStack {
            ForEach(ticks, id: \.self) { tick in
                let on = lit.map { tick >= $0.0 && tick <= $0.1 } ?? false
                Capsule()
                    .fill(on ? tint : track)
                    .frame(width: 8 * unit + 2 * unit, height: 2 * unit)
                    .offset(x: radius - 20 * unit)
                    .rotationEffect(.degrees(start + sweep * fraction(tick)))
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
        let side = Swift.min(48, Swift.max(40, size * 0.17))
        return Button {
            Haptics.tick()
            onCommit(next)
        } label: {
            Image(systemName: direction > 0 ? "chevron.up" : "chevron.down")
                .font(.system(size: 20, weight: .light))
                .frame(width: side, height: side)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .disabled(disabled || next == value)
        .opacity(disabled || next == value ? 0.3 : 1)
        .accessibilityLabel(direction > 0 ? "Raise to \(Temperature.format(next))°" : "Lower to \(Temperature.format(next))°")
    }

    /// Holds the page still and keeps the dashboard's hold to edit away. The gesture claims the touch itself, as it arms,
    /// because `onChange` runs only after the next update, which a busy moment can push past the hold to edit.
    private func claim(_ held: Bool) {
        lock?.locked = held
        lock?.dimming = held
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
                guard !disabled, case .second(true, let drag) = gesture else { return }
                claim(true)
                guard let drag else { return }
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

/// The arc's touch area: a band along it with round ends, the web handle's 22-point hit radius each side, which leaves
/// the gap at the bottom and the middle open.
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

/// A change of target pulsing the card once: warm light from the top when it goes up, cool from the bottom when it
/// goes down. Ports the web's keyframes, opacity 0, 1 at a tenth, 0.6 at 45% and 0, over 1.9 s eased out.
struct ThermostatPulse: Equatable {
    var up: Bool
    var start: Date

    static let duration = 1.9

    func opacity(at date: Date) -> Double {
        let time = date.timeIntervalSince(start) / Self.duration
        guard time > 0, time < 1 else { return 0 }
        let progress = Self.easeOut(time)
        if progress < 0.1 { return progress / 0.1 }
        if progress < 0.45 { return 1 - 0.4 * (progress - 0.1) / 0.35 }
        return 0.6 * (1 - (progress - 0.45) / 0.55)
    }

    /// CSS `ease-out`, cubic-bezier(0, 0, 0.58, 1), solved for the curve's x by bisection.
    private static func easeOut(_ x: Double) -> Double {
        var low = 0.0, high = 1.0, s = x
        for _ in 0..<24 {
            s = (low + high) / 2
            let at = 3 * (1 - s) * s * s * 0.58 + s * s * s
            if at < x { low = s } else { high = s }
        }
        return 3 * (1 - s) * s * s + s * s * s
    }
}

/// Ports the web and the Home Assistant card's glow: warm light from the top while heating and cool light from the bottom
/// while cooling, resting at 0.42 (0.3 in dark), and the pulse of either when the target is raised or lowered.
struct ThermostatGlow: View {
    var heating: Bool
    var cooling: Bool
    var pulse: ThermostatPulse?
    @Environment(\.colorScheme) private var scheme

    private static let warm = (Color(hex: "#ffa351"), Color(hex: "#ffc376"))
    private static let cool = (Color(hex: "#45a4f6"), Color(hex: "#7bd0f9"))

    var body: some View {
        GeometryReader { proxy in
            let resting = scheme == .dark ? 0.3 : 0.42
            ZStack {
                light(Self.warm, top: true, proxy.size).opacity(heating ? resting : 0)
                light(Self.cool, top: false, proxy.size).opacity(cooling ? resting : 0)
                if let pulse {
                    TimelineView(.animation) { context in
                        light(pulse.up ? Self.warm : Self.cool, top: pulse.up, proxy.size)
                            .opacity(pulse.opacity(at: context.date))
                            .blendMode(scheme == .dark ? .screen : .normal)
                    }
                }
            }
        }
        .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.9), value: heating)
        .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.9), value: cooling)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Two radial gradients, as the CSS draws them: 110% by 62% at 6% past the edge fading by 70%, and 60% by 34% on the
    /// edge fading by 80%.
    private func light(_ colors: (Color, Color), top: Bool, _ size: CGSize) -> some View {
        ZStack {
            Rectangle()
                .fill(EllipticalGradient(colors: [colors.0.opacity(top ? 0.95 : 0.9), colors.0.opacity(0)], center: .center, endRadiusFraction: 0.35))
                .frame(width: size.width * 2.2, height: size.height * 1.24)
                .position(x: size.width / 2, y: top ? -size.height * 0.06 : size.height * 1.06)
            Rectangle()
                .fill(EllipticalGradient(colors: [colors.1.opacity(top ? 0.8 : 0.75), colors.1.opacity(0)], center: .center, endRadiusFraction: 0.4))
                .frame(width: size.width * 1.2, height: size.height * 0.68)
                .position(x: size.width / 2, y: top ? 0 : size.height)
        }
    }
}

/// A thermostat's target while it is chosen: shown at once, sent after the taps or the drag pause, and the glow's pulse.
/// A target or mode that lands is offered back as `undo` for five seconds.
@MainActor
@Observable
final class ThermostatSetter {
    struct Undo: Equatable {
        let id = UUID()
        let label: String
        let command: DeviceCommand
    }

    var draft: Double?
    var error: String?
    private(set) var pulse: ThermostatPulse?
    private(set) var undo: Undo?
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
        wait?.cancel()
        wait = nil
        guard value != device.target else { return draft = nil }
        if let from = device.target, !reduce { flash(up: value > from) }
        draft = value
        wait = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            Task { await commit(value, device, store) }
        }
    }

    func send(_ command: DeviceCommand, _ device: Entity<Thermostat>, _ store: HomeStore) {
        Task {
            do {
                try await store.send(.thermostat(device), command)
                error = nil
                if case .thermostatMode(let mode) = command { offer("\(mode == "off" ? "Turned off" : "Set to \(mode.capitalized)")", .thermostatMode(device.mode)) }
            } catch {
                show(error)
            }
        }
    }

    /// Sends the change being offered back, without offering it again.
    func restore(_ device: Entity<Thermostat>, _ store: HomeStore) {
        guard let undo else { return }
        self.undo = nil
        Haptics.tap()
        Task {
            do { try await store.send(.thermostat(device), undo.command); error = nil } catch { show(error) }
        }
    }

    private func offer(_ label: String, _ command: DeviceCommand) {
        let next = Undo(label: label, command: command)
        undo = next
        Task {
            try? await Task.sleep(for: .seconds(5))
            if undo == next { undo = nil }
        }
    }

    private func commit(_ value: Double, _ device: Entity<Thermostat>, _ store: HomeStore) async {
        do {
            try await store.send(.thermostat(device), .targetTemperature(value))
            error = nil
            if let from = device.target { offer("Set to \(Temperature.format(value))°", .targetTemperature(from)) }
        } catch {
            show(error)
        }
        guard draft == value else { return }
        wait = nil
        draft = nil
    }

    private func flash(up: Bool) {
        let next = ThermostatPulse(up: up, start: Date())
        pulse = next
        Task {
            try? await Task.sleep(for: .seconds(ThermostatPulse.duration))
            if pulse == next { pulse = nil }
        }
    }

    private func show(_ error: Error) {
        guard !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
        Haptics.error()
        self.error = error.localizedDescription
    }
}
