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

    /// The dial's colour: warm or cool, the ink for a thermostat holding in auto, and none when it is off.
    var tone: Color? { off ? nil : accent ?? Color.primary.opacity(0.62) }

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

    var canPower: Bool { fields.modes.contains("off") && !modeOrder.isEmpty }

    func fanNote(_ now: Date) -> String? {
        guard fields.fanMode == "on" else { return nil }
        if let left = FanTimer.minutesLeft(fields.fanUntil, now: now) { return "Fan · \(FanTimer.duration(left)) left" }
        return fields.fanTimer == nil ? nil : "Fan on"
    }
}

enum ThermostatModes {
    static let symbols = ["off": "power", "heat": "flame", "cool": "snowflake", "auto": "thermometer.sun", "dry": "drop", "fan": "fan"]
}

/// The thermostat: a dial when the tile is three cells tall, otherwise arrows beside the target in large digits. A tap
/// opens it full screen; only the dial's ring turns it, so a swipe across the tile scrolls the page.
struct ThermostatTile: View {
    let tile: Tile
    let device: Entity<Thermostat>
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var setter = ThermostatSetter()
    @State private var roomy = false

    private var target: Double? { setter.target(device) }
    private var wide: Bool { tile.size.columns >= 4 }
    /// Ports `hasDial`: tiles three cells tall have room for a dial a finger can drag.
    private var dialed: Bool { tile.size.rows >= 3 }
    private var labeledModes: Bool { tile.size.columns >= 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if dialed, let target { dial(target) } else { readout }
            if labeledModes || roomy || dialed { modes }
        }
        .padding(tile.size.columns >= 3 ? 22 : 16)
        .onGeometryChange(for: Bool.self) { $0.size.height > 240 } action: { roomy = $0 }
        .background { ThermostatGlow(heating: device.heating, cooling: device.cooling, pulse: setter.pulse, pulsing: setter.pulsing) }
        .tileSurface(.rest)
        .opacity(device.available ? 1 : 0.55)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
    }

    private var header: some View {
        HStack(spacing: 2) {
            Text(tile.label ?? device.name).font(.subheadline.weight(.medium)).lineLimit(1)
            Spacer(minLength: 6)
            if tile.size.columns >= 3 {
                Button { open(tile.id) } label: { corner("arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open \(device.name) full screen")
                    .accessibilityIdentifier("thermostat-expand")
            }
            Text("°\(device.unit)").font(.footnote).foregroundStyle(.secondary).frame(width: 28, height: 28)
            if device.canPower {
                Button {
                    Haptics.tap()
                    setter.send(.thermostatMode(device.off ? device.modeOrder.first ?? "heat" : "off"), device, store)
                } label: { corner("power") }
                    .buttonStyle(.plain)
                    .foregroundStyle(device.off ? Color.secondary : Color.primary)
                    .accessibilityLabel(device.off ? "Turn \(device.name) on" : "Turn \(device.name) off")
            }
        }
        .padding(.trailing, -4)
    }

    private func corner(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary).frame(width: 28, height: 28).contentShape(.circle)
    }

    private func dial(_ target: Double) -> some View {
        HStack(spacing: 16) {
            ThermostatDial(value: target, current: device.current, min: device.min, max: device.max, step: device.step, tone: device.tone,
                           active: device.heating || device.cooling, disabled: device.off, armDelay: 0.25) { value in
                setter.preview(value)
            } onCommit: { value in
                setter.set(value, device, store, reduce: reduce)
            } label: {
                ThermostatReading(target: target, setting: setter.setting, action: device.actionText, detail: wide ? nil : device.indoor, fan: wide ? nil : device.fanNote(Date()), off: device.off)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("thermostat-dial")
            if wide {
                VStack(alignment: .leading, spacing: 4) {
                    if let current = device.current {
                        Text("Indoor").font(.footnote).foregroundStyle(.secondary)
                        BigDegrees(value: current, size: 56)
                    }
                    if let humidity = device.humidity { Text("Humidity \(Int(humidity.rounded()))%").font(.subheadline).foregroundStyle(.secondary) }
                    if let fan = device.fanNote(Date()) { Label(fan, systemImage: "fan").font(.caption).foregroundStyle(.secondary) }
                    if let error = setter.error { Text(error).font(.footnote).foregroundStyle(.red) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var readout: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                BigDegrees(value: target, size: wide ? 72 : 52)
                    .opacity(device.off ? 0.45 : 1)
                    .accessibilityLabel("Target \(target.map(Temperature.format) ?? "unknown") degrees")
                status
            }
            Spacer(minLength: 8)
            VStack(spacing: 4) {
                step(1)
                step(-1)
            }
            .padding(.trailing, -8)
        }
        .frame(maxHeight: .infinity)
    }

    private var status: some View {
        Group {
            if let error = setter.error {
                Text(error).foregroundStyle(.red)
            } else {
                Text(setter.setting && target != nil ? "Setting to \(Temperature.format(target ?? 0))°" : [device.actionText, device.indoor].compactMap(\.self).joined(separator: " · "))
                    .foregroundStyle(.secondary)
            }
        }
        .font(wide ? .subheadline : .footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func step(_ direction: Double) -> some View {
        let disabled = device.off || target == nil || (direction > 0 ? (target ?? 0) >= device.max : (target ?? 0) <= device.min)
        return Button { setter.nudge(direction, device, store, reduce: reduce) } label: {
            Image(systemName: direction > 0 ? "chevron.up" : "chevron.down")
                .font(.system(size: wide ? 26 : 22, weight: .regular))
                .frame(width: 48, height: wide ? 48 : 40)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(disabled ? Color.secondary.opacity(0.4) : Color.primary)
        .disabled(disabled)
        .accessibilityLabel(direction > 0 ? "Raise temperature" : "Lower temperature")
    }

    private var modes: some View {
        ThermostatModeRow(device: device, labeled: labeledModes, height: wide && !dialed ? 44 : 34) { mode in
            setter.send(.thermostatMode(mode), device, store)
        }
        .frame(maxWidth: .infinity, alignment: dialed ? .center : .leading)
    }
}

/// A temperature in large, light digits with the degree hung off them, so the digits sit on the centre line.
struct BigDegrees: View {
    var value: Double?
    var size: CGFloat

    var body: some View {
        Text(value.map(Temperature.format) ?? "--")
            .font(.system(size: size, weight: .regular))
            .tracking(-size * 0.03)
            .monospacedDigit()
            .contentTransition(.numericText(value: value ?? 0))
            .animation(.smooth(duration: 0.3), value: value)
            .overlay(alignment: .topTrailing) {
                Text("°").font(.system(size: size * 0.5, weight: .regular)).foregroundStyle(.secondary).offset(x: size * 0.19, y: size * 0.04)
            }
            .lineLimit(1)
    }
}

/// The dial's centre: what the thermostat is doing, the target, and the room's reading under it.
struct ThermostatReading: View {
    var target: Double
    var setting: Bool
    var action: String
    var detail: String?
    var fan: String?
    var off: Bool

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width / 0.64
            VStack(spacing: width * 0.012) {
                Text(setting ? "Setting" : action)
                    .font(.system(size: max(11, min(17, width * 0.056)), weight: .medium))
                    .foregroundStyle(.secondary)
                    .contentTransition(.interpolate)
                BigDegrees(value: target, size: width * 0.26)
                    .opacity(off ? 0.45 : 1)
                if let detail { Text(detail).font(.system(size: max(11, min(17, width * 0.054)))).monospacedDigit().foregroundStyle(.secondary) }
                if let fan { Label(fan, systemImage: "fan").font(.system(size: max(10, min(14, width * 0.05)))).monospacedDigit().foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }
}

/// The modes as the web's pills: labelled where they fit, otherwise round icons; the current one filled, warm for heat
/// and cool for cool.
struct ThermostatModeRow: View {
    let device: Entity<Thermostat>
    var labeled = true
    var includeOff = false
    var height: CGFloat = 34
    let choose: (String) -> Void

    private var modes: [String] { (includeOff && device.modes.contains("off") ? ["off"] : []) + device.modeOrder }

    var body: some View {
        if modes.count > 1 {
            ViewThatFits(in: .horizontal) {
                if labeled { row(true) }
                row(false)
            }
        }
    }

    private func row(_ labels: Bool) -> some View {
        HStack(spacing: labels ? 8 : 6) {
            ForEach(modes, id: \.self) { mode in
                let selected = device.mode == mode && (!device.off || mode == "off")
                Button {
                    Haptics.tap()
                    if !selected { choose(mode) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: ThermostatModes.symbols[mode] ?? "circle").font(.system(size: height * 0.42))
                        if labels { Text(mode.capitalized).font(.system(size: height * 0.42, weight: .medium)) }
                    }
                    .padding(.horizontal, labels ? height * 0.36 : 0)
                    .frame(minWidth: height, minHeight: height)
                    .foregroundStyle(selected ? ["heat", "cool"].contains(mode) ? Color.white : Color(uiColor: .systemBackground) : Color.secondary)
                    .background(Capsule().fill(selected ? mode == "heat" ? Color.warm : mode == "cool" ? Color.cool : Color.primary : Color.primary.opacity(0.08)))
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel(mode.capitalized)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(.smooth(duration: 0.25), value: device.mode)
    }
}
