import SwiftUI

/// Ports `activity` from the web and the Home Assistant card: what the thermostat is doing, guessed from its mode and
/// the room when it does not say, and the tone that colours the card.
extension Entity where State == Thermostat {
    var off: Bool { fields.mode == "off" || !base.available }
    var heating: Bool { !off && (["heating", "preheating"].contains(fields.action) || fields.action == nil && ["heat", "auto"].contains(fields.mode) && demand > 0.3) }
    var cooling: Bool { !off && (fields.action == "cooling" || fields.action == nil && ["cool", "auto"].contains(fields.mode) && demand < -0.3) }
    private var demand: Double { (fields.target ?? 0) - (fields.current ?? fields.target ?? 0) }

    /// Warm while heating or in heat, cool while cooling or in cool, none when it is off or holding in another mode.
    var accent: Color? {
        if off { return nil }
        if heating { return ThermostatModes.warm }
        if cooling { return ThermostatModes.cool }
        return fields.mode == "heat" ? ThermostatModes.warm : fields.mode == "cool" ? ThermostatModes.cool : nil
    }

    /// The dial's colour: the accent, the ink at 62% for a thermostat holding in auto, and none when it is off.
    var tone: Color? { off ? nil : accent ?? ThermostatModes.ink.opacity(0.62) }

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

    var status: String { base.available ? [actionText, indoor].compactMap(\.self).joined(separator: " · ") : actionText }

    var modeOrder: [String] { ["heat", "cool", "auto", "dry", "fan"].filter(fields.modes.contains) }

    var canPower: Bool { fields.modes.contains("off") && !modeOrder.isEmpty }

    func fanNote(_ now: Date) -> String? {
        guard fields.fanMode == "on" else { return nil }
        if let left = FanTimer.minutesLeft(fields.fanUntil, now: now) { return "Fan · \(FanTimer.duration(left)) left" }
        return fields.fanTimer == nil ? nil : "Fan on"
    }
}

enum ThermostatModes {
    /// The web's heat and cool, oklch(70% .16 50) and oklch(62% .15 245), on the dial, the fill and the mode pills.
    static let warm = Color(hex: "#eb7c33")
    static let cool = Color(hex: "#168dd9")
    /// The web's foreground, oklch(17%) in light and oklch(98.5%) in dark, as a plain colour, so glass never thins it
    /// the way it does the semantic primary.
    static let ink = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.98, alpha: 1) : UIColor(white: 0.063, alpha: 1) })
    static let paper = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.063, alpha: 1) : UIColor(white: 0.98, alpha: 1) })
    static let symbols = ["off": "power", "heat": "flame", "cool": "snowflake", "auto": "thermometer.sun", "dry": "drop", "fan": "fan"]
}

/// Ports the web's `Thermostat`: a dial on the 3x3 and 4x3 tiles, otherwise the target in large digits with arrows
/// stacked to its right. Compact tiles keep icon modes, which a short one drops; wide ones set the controls to the right.
/// A tap, or the header's history and settings, opens it full screen; only the dial's ring turns it, so a swipe across
/// the tile scrolls the page.
struct ThermostatTile: View {
    let tile: Tile
    let device: Entity<Thermostat>
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @Environment(\.tileNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var setter = ThermostatSetter()
    @State private var size = CGSize(width: 300, height: 300)
    @State private var lastOn: String?

    private enum Layout { case compact, large, wide }

    private var layout: Layout { tile.size.columns >= 4 ? .wide : tile.size == TileSize(3, 3) ? .large : .compact }
    private var dialed: Bool { tile.size.rows >= 3 }
    private var short: Bool { layout == .compact && size.height <= 240 }
    private var target: Double? { setter.target(device) }
    private var padding: CGFloat { min(24, max(12, size.width * 0.06)) }
    /// The web's wide dial panel: the dial takes 1.1 parts and the room's reading 1, with 16 points between.
    private var dialWidth: CGFloat { max(0, size.width - padding * 2 - 16) * 1.1 / 2.1 }

    var body: some View {
        VStack(alignment: .leading, spacing: short ? 0 : 8) {
            header
            Group {
                if dialed, let target { dial(target) } else { readout }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !short { modes }
        }
        .padding(.horizontal, short ? 12 : min(24, max(12, size.width * 0.06)))
        .padding(.top, short ? 12 : min(24, max(12, size.width * 0.06)))
        .padding(.bottom, short ? 8 : min(24, max(12, size.width * 0.06)))
        .background { ThermostatGlow(heating: device.heating, cooling: device.cooling, pulse: setter.pulse) }
        .zoomSource(tile.id, namespace)
        .tileSurface(.rest)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .opacity(device.available ? 1 : 0.55)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .animation(reduce ? nil : .timingCurve(0.2, 0, 0, 1, duration: 0.28), value: device.off)
        .onChange(of: device.mode, initial: true) { _, mode in if mode != "off" { lastOn = mode } }
    }

    /// A thermostat named only for the home, as some integrations name theirs, goes by its room instead.
    private var name: String {
        if let label = tile.label { return label }
        return ["home", "thermostat"].contains(device.name.lowercased()) ? device.room ?? device.name : device.name
    }

    private var header: some View {
        HStack(spacing: 2) {
            Text(name).font(.system(size: short ? 14 : 16, weight: .medium)).lineLimit(1)
            Spacer(minLength: 12)
            HStack(spacing: 0) {
                corner("chart.xyaxis.line", "\(name) temperature history") { open(tile.id) }
                if hasComfort { corner("slider.horizontal.3", "\(name) fan and schedule") { open(tile.id) } }
                Text("°\(device.unit)").font(.system(size: 12)).foregroundStyle(.tertiary).frame(width: 24, height: 24)
                    .accessibilityLabel(device.unit == "F" ? "Fahrenheit" : "Celsius")
                if device.canPower { corner("power", device.off ? "Turn \(name) on" : "Turn \(name) off", lit: !device.off) { togglePower() } }
            }
            .contextMenu {
                Button("History", systemImage: "chart.xyaxis.line") { open(tile.id) }
                if hasComfort { Button("Fan & schedule", systemImage: "slider.horizontal.3") { open(tile.id) } }
                Label("Units: °\(device.unit)", systemImage: "thermometer.medium")
                if device.canPower { Button(device.off ? "Turn on" : "Turn off", systemImage: "power") { togglePower() } }
            }
        }
        .frame(minHeight: 24)
        .padding(.trailing, -4)
    }

    private var hasComfort: Bool { !device.presets.isEmpty || !device.fanModes.isEmpty }

    private func togglePower() {
        Haptics.tap()
        setter.send(.thermostatMode(device.off ? lastOn ?? device.modeOrder.first ?? "heat" : "off"), device, store)
    }

    private func corner(_ symbol: String, _ label: String, lit: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(lit ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tertiary))
                .frame(width: 24, height: 24)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func dial(_ target: Double) -> some View {
        HStack(spacing: 16) {
            ThermostatDial(value: target, current: device.current, min: device.min, max: device.max, step: device.step, tone: device.tone,
                           active: device.heating || device.cooling, disabled: device.off, armDelay: 0.25) { value in
                setter.preview(value)
            } onCommit: { value in
                setter.set(value, device, store, reduce: reduce)
            } label: {
                ThermostatReading(target: target, setting: setter.setting, action: device.actionText, detail: layout == .wide ? nil : device.indoor,
                                  fan: layout == .wide ? nil : device.fanNote(Date()), off: device.off)
            }
            .frame(width: layout == .wide ? dialWidth : nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("thermostat-dial")
            if layout == .wide {
                VStack(alignment: .leading, spacing: 4) {
                    if let current = device.current {
                        Text("Indoor").font(.system(size: 14)).foregroundStyle(.secondary)
                        BigDegrees(value: current, size: min(72, max(36, size.height * 0.18)))
                    }
                    if let humidity = device.humidity { Text("Humidity \(Int(humidity.rounded()))%").font(.system(size: 16)).foregroundStyle(.secondary) }
                    fanLine
                    if let error = setter.error { Text(error).font(.system(size: 14)).foregroundStyle(.red) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var readout: some View {
        let reading = layout == .wide ? min(92, max(44, size.height * 0.24)) : min(60, max(34, size.width * 0.22))
        return HStack(alignment: .center, spacing: layout == .wide ? 16 : 8) {
            VStack(alignment: .leading, spacing: layout == .wide ? 10 : 2) {
                HStack(alignment: .center, spacing: layout == .wide ? 18 : 8) {
                    BigDegrees(value: target, size: reading)
                        .opacity(device.off ? 0.45 : 1)
                        .accessibilityLabel("Target \(target.map(Temperature.format) ?? "unknown") degrees")
                    if layout == .wide { steps }
                }
                status
                if !short { fanLine }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if layout != .wide { steps.padding(.trailing, -8) }
        }
    }

    private var steps: some View {
        VStack(spacing: layout == .wide ? 4 : 0) {
            step(1)
            step(-1)
        }
    }

    private var status: some View {
        Group {
            if let error = setter.error {
                Text(error).foregroundStyle(.red)
            } else if layout == .wide, !setter.setting, device.available, device.current != nil {
                HStack(spacing: Space.s) {
                    Text(device.actionText)
                    if let current = device.current { Label("\(Temperature.format(current))°", systemImage: "thermometer.medium") }
                    if let humidity = device.humidity { Label("\(Int(humidity.rounded()))%", systemImage: "humidity") }
                }
                .labelStyle(ReadingLabelStyle())
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
            } else {
                Text(setter.setting && target != nil ? "Setting to \(Temperature.format(target ?? 0))°" : device.status)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.28), value: device.status)
            }
        }
        .font(.system(size: layout == .wide ? 14 : short ? 12 : size.width <= 200 ? 11 : 14))
        .lineLimit(1)
        .truncationMode(.tail)
    }

    @ViewBuilder private var fanLine: some View {
        if let fan = device.fanNote(Date()) {
            Label(fan, systemImage: "fan").font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).labelStyle(.titleAndIcon)
        }
    }

    private func step(_ direction: Double) -> some View {
        let disabled = device.off || target == nil || (direction > 0 ? (target ?? 0) >= device.max : (target ?? 0) <= device.min)
        let width = layout == .wide ? min(64, max(52, size.width * 0.1)) : min(48, max(36, size.width * 0.15))
        let height = layout == .wide ? min(44, max(36, size.height * 0.12)) : min(44, max(34, size.width * 0.13))
        return Button { setter.nudge(direction, device, store, reduce: reduce) } label: {
            Image(systemName: direction > 0 ? "chevron.up" : "chevron.down")
                .font(.system(size: layout == .wide ? 20 : 24, weight: .light))
                .frame(width: width, height: height)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary)
        .opacity(disabled ? 0.3 : 1)
        .disabled(disabled)
        .accessibilityLabel(direction > 0 ? "Raise temperature" : "Lower temperature")
    }

    @ViewBuilder private var modes: some View {
        let style: ThermostatModeRow.Style = switch layout {
        case .compact: .icons(min(36, max(28, size.width * 0.12)))
        case .large: .pills(height: 34, text: 14)
        case .wide: .pills(height: min(40, max(32, size.height * 0.11)), text: 14)
        }
        ThermostatModeRow(device: device, style: style, spacing: layout == .wide ? 8 : 4) { mode in
            setter.send(.thermostatMode(mode), device, store)
        }
        .frame(maxWidth: .infinity, alignment: dialed ? .center : .leading)
    }
}

/// A temperature in large digits of the regular weight, tracked in as the web's display type, with the degree hung off
/// them at half size, so the digits sit on the centre line.
struct BigDegrees: View {
    var value: Double?
    var size: CGFloat

    var body: some View {
        Text(value.map(Temperature.format) ?? "--")
            .font(.system(size: size, weight: .regular))
            .tracking(-size * 0.03)
            .monospacedDigit()
            .contentTransition(.numericText(value: value ?? 0))
            .animation(.smooth(duration: 0.45), value: value)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(height: size)
            .overlay(alignment: .topTrailing) {
                Text("°")
                    .font(.system(size: size * 0.5, weight: .regular))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .offset(x: size * 0.17, y: size * 0.06)
            }
    }
}

/// The dial's centre: what the thermostat is doing, the target, and the room's reading under it, sized as the web's
/// shares of the dial.
struct ThermostatReading: View {
    var target: Double
    var setting: Bool
    var action: String
    var detail: String?
    var fan: String?
    var off: Bool

    var body: some View {
        GeometryReader { proxy in
            let dial = proxy.size.width / 0.64
            VStack(spacing: 2) {
                Text(setting ? "Setting" : action)
                    .font(.system(size: min(15, max(11, dial * 0.056)), weight: .medium))
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.28), value: setting ? "Setting" : action)
                BigDegrees(value: target, size: dial * 0.26)
                    .opacity(off ? 0.45 : 1)
                if let detail { Text(detail).font(.system(size: min(15, max(11, dial * 0.054)))).monospacedDigit().foregroundStyle(.secondary) }
                if let fan { Label(fan, systemImage: "fan").font(.system(size: min(13, max(10, dial * 0.05)))).monospacedDigit().foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }
}

/// The modes as the web's pills: the current one filled with the ink, warm for heat and cool for cool, and quiet again
/// while the thermostat is off.
struct ThermostatModeRow: View {
    enum Style: Equatable {
        case pills(height: CGFloat, text: CGFloat)
        case icons(CGFloat)
    }

    let device: Entity<Thermostat>
    var style: Style = .pills(height: 34, text: 14)
    var includeOff = false
    var spacing: CGFloat = 4
    let choose: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var modes: [String] { (includeOff && device.modes.contains("off") ? ["off"] : []) + device.modeOrder }

    var body: some View {
        if modes.count > 1 {
            ViewThatFits(in: .horizontal) {
                row(style)
                if case .pills(let height, _) = style { row(.icons(height)) }
            }
        }
    }

    private func row(_ style: Style) -> some View {
        HStack(spacing: spacing) {
            ForEach(modes, id: \.self) { mode in
                let selected = device.mode == mode && (!device.off || mode == "off")
                Button {
                    Haptics.tap()
                    if !selected { choose(mode) }
                } label: {
                    label(mode, style)
                        .symbolEffect(.breathe, isActive: selected && !reduceMotion && (mode == "heat" ? device.heating : mode == "cool" && device.cooling))
                        .foregroundStyle(selected ? ["heat", "cool"].contains(mode) ? Color.white : ThermostatModes.paper : Color.primary.opacity(0.8))
                        .background(Capsule().fill(selected ? mode == "heat" ? ThermostatModes.warm : mode == "cool" ? ThermostatModes.cool : ThermostatModes.ink : Color.primary.opacity(0.05)))
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(selected ? 0 : 0.14), lineWidth: 1))
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel(mode.capitalized)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.16), value: device.mode)
        .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.16), value: device.off)
    }

    @ViewBuilder private func label(_ mode: String, _ style: Style) -> some View {
        switch style {
        case .pills(let height, let text):
            HStack(spacing: 6) {
                Image(systemName: ThermostatModes.symbols[mode] ?? "circle").font(.system(size: text + 2))
                Text(mode.capitalized).font(.system(size: text, weight: .medium))
            }
            .padding(.horizontal, 12)
            .frame(height: height)
        case .icons(let side):
            Image(systemName: ThermostatModes.symbols[mode] ?? "circle").font(.system(size: side * 0.44)).frame(width: side, height: side)
        }
    }
}

private struct ReadingLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 12)).foregroundStyle(.tertiary)
            configuration.title
        }
    }
}
