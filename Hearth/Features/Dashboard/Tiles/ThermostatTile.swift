import SwiftUI

extension Entity where State == Thermostat {
    var off: Bool { fields.mode == "off" || !base.available }
    var heating: Bool { !off && (fields.action == "heating" || fields.action == nil && ["heat", "auto"].contains(fields.mode) && demand > 0.3) }
    var cooling: Bool { !off && (fields.action == "cooling" || fields.action == nil && ["cool", "auto"].contains(fields.mode) && demand < -0.3) }
    private var demand: Double { (fields.target ?? 0) - (fields.current ?? fields.target ?? 0) }

    var accent: Color? {
        if off { return nil }
        if heating || fields.mode == "heat" { return .warm }
        if cooling || fields.mode == "cool" { return .cool }
        return nil
    }

    var actionText: String {
        if !base.available { return "Unavailable" }
        if fields.mode == "off" { return "Off" }
        if heating { return "Heating" }
        if cooling { return "Cooling" }
        return fields.mode == "dry" ? "Drying" : fields.mode == "fan" ? "Fan only" : "Holding"
    }

    var indoor: String? {
        guard let current = fields.current else { return nil }
        return "Indoor \(Temperature.format(current))°" + (fields.humidity.map { " · \(Int($0.rounded()))%" } ?? "")
    }

    var modeOrder: [String] { ["heat", "cool", "auto", "dry", "fan"].filter(fields.modes.contains) }
}

enum ThermostatModes {
    static let symbols = ["off": "power", "heat": "flame", "cool": "snowflake", "auto": "thermometer.sun", "dry": "drop", "fan": "fan"]
}

/// The thermostat: a dial when the tile is three cells tall, otherwise arrows beside the target in large digits.
/// A change is sent once the taps or the drag stop.
struct ThermostatTile: View {
    let tile: Tile
    let device: Entity<Thermostat>
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var draft: Double?
    @State private var pending: Task<Void, Never>?
    @State private var error: String?
    @State private var roomy = false
    @State private var pulse: Color = .clear
    @State private var pulsing = 0.0

    private var target: Double? { draft ?? device.target }
    private var wide: Bool { tile.size.columns >= 4 }
    private var large: Bool { tile.size == TileSize(3, 3) }
    /// Ports `hasDial`: tiles three cells tall have room for a dial a finger can drag.
    private var dialed: Bool { tile.size.rows >= 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 4)
            if dialed, let target {
                dial(target)
            } else if large {
                VStack(spacing: 2) {
                    step(1)
                    reading
                    status.multilineTextAlignment(.center)
                    step(-1)
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        reading
                        status
                    }
                    Spacer(minLength: 8)
                    VStack(spacing: 6) {
                        step(1)
                        step(-1)
                    }
                }
            }
            Spacer(minLength: 4)
            if wide || large { modes } else if !dialed, roomy { compactModes }
        }
        .padding(tile.size.columns >= 3 ? 22 : 16)
        .onGeometryChange(for: Bool.self) { $0.size.height > 240 } action: { roomy = $0 }
        .background { glow }
        .tileSurface(.rest)
        .opacity(device.available ? 1 : 0.55)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
    }

    private func dial(_ target: Double) -> some View {
        HStack(spacing: 24) {
            ThermostatDial(value: target, current: device.current, min: device.min, max: device.max, step: device.step, accent: device.accent, disabled: device.off, armDelay: 0.25) { value in
                if value != target { flash(value > target ? 1 : -1) }
                draft = value
                pending?.cancel()
                pending = nil
            } onCommit: { value in
                schedule(value)
            } label: {
                VStack(spacing: 0) {
                    Text(pending != nil ? "Setting" : device.actionText).font(.footnote.weight(.medium)).foregroundStyle(device.accent ?? .secondary)
                    HStack(alignment: .top, spacing: 1) {
                        Text(Temperature.format(target))
                            .font(.system(size: 54, weight: .medium))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: target))
                        Text("°").font(.system(size: 24, weight: .medium)).foregroundStyle(.secondary)
                    }
                    if !wide, let indoor = device.indoor { Text(indoor).font(.caption).foregroundStyle(.secondary) }
                }
                .minimumScaleFactor(0.6)
            }
            .aspectRatio(1, contentMode: .fit)
            if wide {
                VStack(alignment: .leading, spacing: 4) {
                    if let current = device.current {
                        Text("Indoor").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                        Text("\(Temperature.format(current))°").font(.system(size: 40, weight: .medium)).monospacedDigit()
                    }
                    if let humidity = device.humidity { Text("Humidity \(Int(humidity.rounded()))%").font(.footnote).foregroundStyle(.secondary) }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(tile.label ?? device.name).font(.subheadline.weight(.medium)).lineLimit(1)
            Spacer()
            Text("°\(device.unit)").font(.footnote).foregroundStyle(.secondary)
            if device.modes.contains("off"), !device.modeOrder.isEmpty {
                Button {
                    Haptics.tap()
                    send(.thermostatMode(device.off ? device.modeOrder.first ?? "heat" : "off"))
                } label: {
                    Image(systemName: "power").font(.footnote.weight(.medium)).frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .foregroundStyle(device.off ? Color.secondary : Color.primary)
                .accessibilityLabel(device.off ? "Turn \(device.name) on" : "Turn \(device.name) off")
            }
        }
    }

    private var reading: some View {
        HStack(alignment: .top, spacing: 2) {
            Text(target.map(Temperature.format) ?? "--")
                .font(.system(size: tile.size.columns >= 3 ? 72 : 46))
                .tracking(tile.size.columns >= 3 ? -2.2 : -1.4)
                .monospacedDigit()
                .contentTransition(.numericText(value: target ?? 0))
                .animation(.snappy(duration: 0.3), value: target)
            Text("°").font(.system(size: tile.size.columns >= 3 ? 32 : 22)).foregroundStyle(.secondary)
        }
        .foregroundStyle(device.off ? Color.secondary : Color.primary)
        .onTapGesture { open(tile.id) }
        .accessibilityLabel("Target \(target.map(Temperature.format) ?? "unknown") degrees")
    }

    private var status: some View {
        Group {
            if let error {
                Text(error).foregroundStyle(.red)
            } else {
                Text(pending != nil && target != nil ? "Setting to \(Temperature.format(target ?? 0))°" : [device.actionText, device.indoor].compactMap(\.self).joined(separator: " · "))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func step(_ direction: Double) -> some View {
        let disabled = device.off || target == nil || (direction > 0 ? (target ?? 0) >= device.max : (target ?? 0) <= device.min)
        return Button { nudge(direction) } label: {
            Image(systemName: direction > 0 ? "chevron.up" : "chevron.down")
                .font(.system(size: 22, weight: .medium))
                .frame(width: 48, height: 40)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(disabled ? Color.secondary.opacity(0.4) : Color.primary)
        .disabled(disabled)
        .accessibilityLabel(direction > 0 ? "Raise temperature" : "Lower temperature")
    }

    private var modes: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(device.modeOrder, id: \.self) { mode in
                    ModeButton(mode: mode, selected: device.mode == mode) {
                        Haptics.tap()
                        send(.thermostatMode(mode))
                    }
                }
            }
        }
    }

    /// A two-by-two tile with the height for it keeps the modes as a row of round icons, as the web's compact tile does.
    private var compactModes: some View {
        HStack(spacing: 4) {
            ForEach(device.modeOrder, id: \.self) { mode in
                let selected = device.mode == mode && !device.off
                Button {
                    Haptics.tap()
                    if !selected { send(.thermostatMode(mode)) }
                } label: {
                    Image(systemName: ThermostatModes.symbols[mode] ?? "circle")
                        .font(.system(size: 14))
                        .frame(width: 34, height: 34)
                        .foregroundStyle(!selected ? Color.secondary : ["heat", "cool"].contains(mode) ? Color.white : Color(uiColor: .systemBackground))
                        .background(Circle().fill(selected ? (mode == "cool" ? Color.cool : mode == "heat" ? Color.warm : Color.primary) : Color.gray.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.capitalized)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var glow: some View {
        ZStack {
            RadialGradient(colors: [(device.accent ?? .clear).opacity(device.heating || device.cooling ? 0.42 : 0.16), .clear], center: device.cooling ? .bottom : .top, startRadius: 0, endRadius: 360)
                .animation(.smooth(duration: 0.6), value: device.accent)
            RadialGradient(colors: [pulse.opacity(0.5 * pulsing), .clear], center: pulse == .cool ? .bottom : .top, startRadius: 0, endRadius: 380)
        }
    }

    /// Warms the tile while the target goes up and cools it while it goes down, fading over two seconds, as the web's does.
    private func flash(_ direction: Double) {
        pulse = direction > 0 ? .warm : .cool
        withAnimation(.easeOut(duration: 0.15)) { pulsing = 1 }
        withAnimation(.easeOut(duration: 1.7).delay(0.15)) { pulsing = 0 }
    }

    private func nudge(_ direction: Double) {
        guard let current = target else { return }
        let next = min(device.max, max(device.min, ((current + direction * device.step) / device.step).rounded() * device.step))
        guard next != current else { return }
        Haptics.tick()
        flash(direction)
        draft = next
        schedule(next)
    }

    /// Waits for the taps or the drag to stop, then sends in a task of its own, so a newer change cancels only the wait
    /// and never a request already on its way.
    private func schedule(_ next: Double) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            Task { await commit(next) }
        }
    }

    private func commit(_ value: Double) async {
        do {
            try await store.send(.thermostat(device), .targetTemperature(value))
            error = nil
        } catch {
            show(error)
        }
        guard draft == value else { return }
        pending = nil
        draft = nil
    }

    private func send(_ command: DeviceCommand) {
        Task {
            do { try await store.send(.thermostat(device), command); error = nil } catch { show(error) }
        }
    }

    private func show(_ error: Error) {
        guard !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
        Haptics.error()
        self.error = error.localizedDescription
    }
}

struct ModeButton: View {
    let mode: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let button = Button(action: { if !selected { action() } }) {
            Label(mode.capitalized, systemImage: ThermostatModes.symbols[mode] ?? "circle")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 2)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        if selected {
            button.buttonStyle(.glassProminent).tint(mode == "cool" ? Color.cool : mode == "heat" ? Color.warm : Color.onInk)
        } else {
            button.buttonStyle(.glass)
        }
    }
}
