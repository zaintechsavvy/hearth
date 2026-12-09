import SwiftUI

/// The thermostat opened large: a dial a finger drags round, its modes, and its comfort and fan settings.
struct ThermostatControls: View {
    let device: Entity<Thermostat>
    @Environment(HomeStore.self) private var store
    @State private var draft: Double?
    @State private var error: String?

    private var target: Double? { draft ?? device.target }

    var body: some View {
        VStack(spacing: 22) {
            if let target {
                ThermostatDial(value: target, current: device.current, min: device.min, max: device.max, step: device.step, accent: device.accent, disabled: device.off) { value in
                    draft = value
                } onCommit: { value in
                    Task {
                        do { try await store.send(.thermostat(device), .targetTemperature(value)); error = nil } catch { self.error = error.localizedDescription }
                        draft = nil
                    }
                } label: {
                    VStack(spacing: 2) {
                        Text(device.actionText).font(.subheadline.weight(.medium)).foregroundStyle(device.accent ?? .secondary)
                        HStack(alignment: .top, spacing: 2) {
                            Text(Temperature.format(target))
                                .font(.system(size: 76, weight: .medium))
                                .monospacedDigit()
                                .contentTransition(.numericText(value: target))
                            Text("°").font(.system(size: 32, weight: .medium)).foregroundStyle(.secondary)
                        }
                        if let indoor = device.indoor { Text(indoor).font(.footnote).foregroundStyle(.secondary) }
                    }
                }
                .frame(width: 290, height: 290)
                .padding(.top, 8)
            }
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(device.modes.filter { $0 == "off" } + device.modeOrder, id: \.self) { mode in
                        ModeButton(mode: mode, selected: device.mode == mode) {
                            Haptics.tap()
                            send(.thermostatMode(mode))
                        }
                    }
                }
            }
            if !device.presets.isEmpty || !device.fanModes.isEmpty {
                HStack(spacing: 12) {
                    if !device.presets.isEmpty { picker("Comfort", device.preset, device.presets) { send(.thermostatPreset($0)) } }
                    if !device.fanModes.isEmpty { picker("Fan", device.fanMode, device.fanModes) { send(.thermostatFan($0)) } }
                }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .frame(maxWidth: .infinity)
    }

    private func picker(_ title: String, _ value: String?, _ options: [String], choose: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button { choose(option) } label: {
                    if option == value { Label(option.capitalized, systemImage: "checkmark") } else { Text(option.capitalized) }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(value?.capitalized ?? "None").font(.subheadline.weight(.medium)).foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
    }

    private func send(_ command: DeviceCommand) {
        Task {
            do { try await store.send(.thermostat(device), command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

/// A 270° dial, gap at the bottom: the arc fills to the target, and a tick marks the room's temperature.
struct ThermostatDial<Label: View>: View {
    var value: Double
    var current: Double?
    var min: Double
    var max: Double
    var step: Double
    var accent: Color?
    var disabled: Bool
    /// How long a finger rests before it turns the dial; a dial on the dashboard waits, so a swipe across it scrolls.
    var armDelay: Double = 0
    var onChange: (Double) -> Void
    var onCommit: (Double) -> Void
    @ViewBuilder var label: () -> Label
    @Environment(\.scrollLock) private var lock
    /// Whether the touch under way began on the ring, decided at its first move, so a drag from the middle or across the
    /// tile scrolls the page instead.
    @GestureState private var onRing: Bool?
    @State private var turned = false

    private let start = 135.0, sweep = 270.0

    private func fraction(_ value: Double) -> Double { Swift.max(0, Swift.min(1, (value - min) / Swift.max(0.001, max - min))) }

    var body: some View {
        GeometryReader { proxy in
            let size = Swift.min(proxy.size.width, proxy.size.height)
            let radius = size / 2 - 18
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            let tint = accent ?? Color.secondary
            let point = { (f: Double) -> CGPoint in
                let angle = Angle.degrees(start + sweep * f).radians
                return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            }
            ZStack {
                Circle().trim(from: 0, to: 0.75)
                    .stroke(Color.primary.opacity(0.1), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(start))
                    .frame(width: radius * 2, height: radius * 2)
                Circle().trim(from: 0, to: 0.75 * fraction(value))
                    .stroke(AngularGradient(colors: [tint.opacity(0.45), tint], center: .center, startAngle: .degrees(0), endAngle: .degrees(sweep * fraction(value))),
                            style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(start))
                    .frame(width: radius * 2, height: radius * 2)
                if let current {
                    Capsule().fill(Color.primary.opacity(0.55)).frame(width: 3, height: 22)
                        .rotationEffect(.degrees(start + sweep * fraction(current) + 90))
                        .position(point(fraction(current)))
                }
                Circle().fill(.white).frame(width: 30, height: 30).shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                    .position(point(fraction(value)))
                label()
            }
            .glassEffect(.regular, in: .circle)
            .opacity(disabled ? 0.5 : 1)
            .contentShape(.circle)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: armDelay, maximumDistance: 8)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .updating($onRing) { gesture, ring, _ in
                        guard ring == nil, case .second(true, let drag?) = gesture else { return }
                        ring = abs(hypot(drag.startLocation.x - center.x, drag.startLocation.y - center.y) - radius) <= 30
                    }
                    .onChanged { gesture in
                        guard !disabled, onRing == true, case .second(true, let drag?) = gesture else { return }
                        turned = true
                        var angle = Angle(radians: atan2(drag.location.y - center.y, drag.location.x - center.x)).degrees - start
                        if angle < 0 { angle += 360 }
                        if angle > sweep { angle = angle > sweep + (360 - sweep) / 2 ? 0 : sweep }
                        let next = ((min + (max - min) * angle / sweep) / step).rounded() * step
                        if next != value { Haptics.tick(); onChange(next) }
                    }
                    .onEnded { _ in
                        if turned { onCommit(value) }
                        turned = false
                    }
            )
            .onChange(of: onRing) { _, ring in lock?.locked = ring == true }
            .animation(.snappy(duration: 0.2), value: value)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAdjustableAction { direction in
            onCommit(Swift.min(max, Swift.max(min, value + (direction == .increment ? step : -step))))
        }
    }
}
