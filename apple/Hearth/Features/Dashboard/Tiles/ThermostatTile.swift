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
        if base.unknown { return "Checking" }
        if !base.available { return "Unavailable" }
        if fields.mode == "off" { return "Off" }
        if heating { return "Heating" }
        if cooling { return "Cooling" }
        return fields.mode == "dry" ? "Drying" : fields.mode == "fan" ? "Fan only" : "Holding"
    }

    /// What a tile shows under its large number: the room's reading under the set temperature, only the humidity
    /// under the room's own reading.
    func detail(showingTarget: Bool) -> String? {
        guard showingTarget, let current = fields.current else { return fields.humidity.map { "\(Int($0.rounded()))% humidity" } }
        return "Indoor \(Temperature.format(current))°" + (fields.humidity.map { " · \(Int($0.rounded()))%" } ?? "")
    }

    func status(showingTarget: Bool) -> String {
        base.available ? [actionText, detail(showingTarget: showingTarget)].compactMap(\.self).joined(separator: " · ") : actionText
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
    /// The web's heat and cool, oklch(70% .16 50) and oklch(62% .15 245), on the dial, the fill and the mode pills.
    static let warm = Color(hex: "#eb7c33")
    static let cool = Color(hex: "#168dd9")
    /// The web's foreground, oklch(17%) in light and oklch(98.5%) in dark, as a plain colour, so glass never thins it
    /// the way it does the semantic primary.
    static let ink = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.98, alpha: 1) : UIColor(white: 0.063, alpha: 1) })
    static let paper = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.063, alpha: 1) : UIColor(white: 0.98, alpha: 1) })
    static let symbols = ["off": "power", "heat": "flame", "cool": "snowflake", "auto": "thermometer.sun", "dry": "drop", "fan": "fan"]
}

/// Ports the web's `Thermostat`. The 3x3 tile is the dial over the mode chips, and the 4x3 the dial with the chips stacked
/// beside it, the name too where the tile is short, as a phone draws it; the wide 4x2 is the target in large digits with
/// arrows to its right and the chips below; the compact 2x2 is the temperature over its name and state,
/// with minus and plus along the bottom. A tap opens it full screen, with its history and comfort settings; only the
/// dial's ring turns it, so a swipe across the tile scrolls the page.
struct ThermostatTile: View {
    let tile: Tile
    let device: Entity<Thermostat>
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @Environment(\.tileNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var scheme
    @State private var setter = ThermostatSetter()
    @State private var size = CGSize(width: 300, height: 300)
    @State private var lastOn: String?

    private enum Layout { case compact, dial, wide }

    private var layout: Layout { tile.size.rows >= 3 ? .dial : tile.size.columns >= 4 ? .wide : .compact }
    private var target: Double? { setter.target(device) }
    /// On, the set temperature is the large number with the room's under it; off, the room's own reading is.
    private var showsTarget: Bool { !device.off && target != nil }
    private var reading: Double? { showsTarget ? target : device.current }
    private var padding: CGFloat { min(24, max(12, size.width * 0.06)) }
    private var type: TileType { TileType(tile.size, regular: sizeClass == .regular) }

    var body: some View {
        Group {
            if layout == .compact {
                compact
            } else if layout == .dial, tile.size.columns >= 4, let target {
                let short = size.width > size.height * 1.5
                VStack(alignment: .leading, spacing: 8) {
                    if !short { header }
                    GeometryReader { proxy in
                        let side = min(proxy.size.height, proxy.size.width * (short ? 0.56 : 0.66))
                        HStack(spacing: short ? 12 : 0) {
                            dial(target).frame(width: side, height: side)
                            VStack(spacing: 8) {
                                if short { header }
                                modes(stacked: short ? side - 44 : side).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: short ? .leading : .center)
                            }
                        }
                    }
                }
                .padding(padding)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    header
                    Group {
                        if layout == .dial, let target { dial(target) } else { readout }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    modes
                }
                .padding(padding)
            }
        }
        .background { ThermostatGlow(heating: device.heating, cooling: device.cooling, pulse: setter.pulse) }
        .zoomSource(tile.id, namespace)
        .tileSurface(.rest)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .opacity(device.available ? 1 : 0.55)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .animation(reduce ? nil : .timingCurve(0.2, 0, 0, 1, duration: 0.28), value: device.off)
        .onChange(of: device.mode, initial: true) { _, mode in if mode != "off" { lastOn = mode } }
    }

    /// The name in the tiles' type, and power as the one control up here: history and comfort are a tap away full screen.
    private var header: some View {
        HStack(spacing: 8) {
            Text(tile.label ?? device.name)
                .font(type.name)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            power
        }
        .frame(minHeight: 36)
        .padding(.trailing, -4)
    }

    @ViewBuilder private var power: some View {
        if device.canPower {
            Button {
                Haptics.tap()
                setter.send(.thermostatMode(device.off ? lastOn ?? device.modeOrder.first ?? "heat" : "off"), device, store)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(device.off ? Color.secondary : Color.primary)
                    .frame(width: 36, height: 36)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(device.off ? "Turn \(device.name) on" : "Turn \(device.name) off")
        }
    }

    /// Apple Home's small thermostat: the temperature leads, the name and what it is doing sit under it, and minus and plus
    /// share the bottom edge, drawn as a lock tile's button so the two read as one row.
    private var compact: some View {
        let inset: CGFloat = 10
        let digits = min(60, max(40, size.width * (sizeClass == .compact ? 0.28 : 0.26)))
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 4) {
                    BigDegrees(value: reading, size: digits)
                        .opacity(device.off ? 0.45 : 1)
                        .accessibilityLabel("\(showsTarget ? "Set to" : "Indoor") \(reading.map(Temperature.format) ?? "unknown") degrees")
                    Spacer(minLength: 0)
                    power.padding(.trailing, -8).padding(.top, -6)
                }
                Spacer(minLength: 4)
                TileCaption(name: tile.label ?? device.name, state: setter.error ?? compactState, type: type, ink: .rest, stateColor: setter.error == nil ? nil : .red)
                    .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.28), value: compactState)
            }
            .padding([.top, .horizontal], type.padding - inset)
            HStack(spacing: 8) {
                adjust(-1, shape: RoundedRectangle(cornerRadius: Tiles.radius - inset, style: .continuous))
                adjust(1, shape: RoundedRectangle(cornerRadius: Tiles.radius - inset, style: .continuous))
            }
            .frame(height: 44)
        }
        .padding(inset)
    }

    private var compactState: String {
        if setter.setting, let target { return "Setting to \(Temperature.format(target))°" }
        guard showsTarget, let current = device.current else { return device.actionText }
        return "\(device.actionText) · Indoor \(Temperature.format(current))°"
    }

    private func dial(_ target: Double) -> some View {
        ThermostatDial(value: target, current: device.current, min: device.min, max: device.max, step: device.step, tone: device.tone,
                       active: device.heating || device.cooling, disabled: device.off, armDelay: 0.25) { value in
            setter.preview(value)
        } onCommit: { value in
            setter.set(value, device, store, reduce: reduce)
        } label: {
            ThermostatReading(value: reading, setting: setter.setting, action: device.actionText, detail: device.detail(showingTarget: showsTarget),
                              fan: device.fanNote(Date()), dimmed: device.off)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("thermostat-dial")
    }

    private var readout: some View {
        let digits = (layout == .wide ? min(112, max(48, size.height * 0.3)) : min(60, max(34, size.width * 0.22))) * (sizeClass == .compact ? 0.87 : 1)
        return HStack(alignment: .center, spacing: layout == .wide ? 16 : 8) {
            VStack(alignment: .leading, spacing: layout == .wide ? 8 : 2) {
                BigDegrees(value: reading, size: digits)
                    .opacity(device.off ? 0.45 : 1)
                    .accessibilityLabel("\(showsTarget ? "Set to" : "Indoor") \(reading.map(Temperature.format) ?? "unknown") degrees")
                status
                fanLine
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: layout == .wide ? 8 : 0) {
                step(1)
                step(-1)
            }
            .padding(.trailing, -8)
        }
    }

    private var status: some View {
        Group {
            if let error = setter.error {
                Text(error).foregroundStyle(.red)
            } else {
                let text = setter.setting && target != nil ? "Setting to \(Temperature.format(target ?? 0))°" : device.status(showingTarget: showsTarget)
                Text(text)
                    .foregroundStyle(TileTone.rest.secondary)
                    .contentTransition(.opacity)
                    .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.28), value: text)
                    .tileValue()
            }
        }
        .font(type.state)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .truncationMode(.tail)
    }

    @ViewBuilder private var fanLine: some View {
        if let fan = device.fanNote(Date()) {
            Label(fan, systemImage: "fan").font(.system(size: 13)).monospacedDigit().foregroundStyle(TileTone.rest.secondary).labelStyle(.titleAndIcon)
        }
    }

    private func canStep(_ direction: Double) -> Bool {
        guard !device.off, let target else { return false }
        return direction > 0 ? target < device.max : target > device.min
    }

    private func step(_ direction: Double) -> some View {
        let width = layout == .wide ? min(64, max(52, size.width * 0.1)) : min(48, max(36, size.width * 0.15))
        let height = layout == .wide ? min(56, max(44, size.height * 0.15)) : min(44, max(34, size.width * 0.13))
        return Button { setter.nudge(direction, device, store, reduce: reduce) } label: {
            Image(systemName: direction > 0 ? "chevron.up" : "chevron.down")
                .font(.system(size: 24, weight: .light))
                .frame(width: width, height: height)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary)
        .opacity(canStep(direction) ? 1 : 0.35)
        .disabled(!canStep(direction))
        .accessibilityLabel(direction > 0 ? "Raise temperature" : "Lower temperature")
    }

    private func adjust(_ direction: Double, shape: some InsettableShape) -> some View {
        Button { setter.nudge(direction, device, store, reduce: reduce) } label: {
            Image(systemName: direction > 0 ? "plus" : "minus")
                .font(.system(size: 18, weight: .semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(shape.fill(Color.white.opacity(scheme == .dark ? 0.1 : 0.7)))
                .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(Color.primary)
        .opacity(canStep(direction) ? 1 : 0.4)
        .disabled(!canStep(direction))
        .accessibilityLabel(direction > 0 ? "Raise temperature" : "Lower temperature")
    }

    /// The chips stacked beside a dial of `side` points, sized to it.
    private func modes(stacked side: CGFloat) -> some View {
        let chip = ThermostatModeRow.Chip(height: min(46, max(36, side * 0.17)), text: min(17, max(14, side * 0.062)))
        return ThermostatModeRow(device: device, chip: chip, axis: .vertical, spacing: 8) { mode in
            setter.send(.thermostatMode(mode), device, store)
        }
    }

    private var modes: some View {
        let chip: ThermostatModeRow.Chip = switch layout {
        case .wide: ThermostatModeRow.Chip(height: min(52, max(40, size.height * 0.15)), text: 16)
        default: ThermostatModeRow.Chip(height: 34, text: 14)
        }
        return ThermostatModeRow(device: device, chip: chip, spacing: layout == .wide ? 8 : 6) { mode in
            setter.send(.thermostatMode(mode), device, store)
        }
        .frame(maxWidth: .infinity, alignment: layout == .dial ? .center : .leading)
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
    var value: Double?
    var setting: Bool
    var action: String
    var detail: String?
    var fan: String?
    var dimmed: Bool

    var body: some View {
        GeometryReader { proxy in
            let dial = proxy.size.width / 0.64
            VStack(spacing: 2) {
                Text(setting ? "Setting" : action)
                    .font(.system(size: min(15, max(11, dial * 0.056)), weight: .medium))
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.28), value: setting ? "Setting" : action)
                BigDegrees(value: value, size: dial * 0.26)
                    .opacity(dimmed ? 0.45 : 1)
                if let detail { Text(detail).font(.system(size: min(15, max(11, dial * 0.054)))).monospacedDigit().foregroundStyle(.secondary) }
                if let fan { Label(fan, systemImage: "fan").font(.system(size: min(13, max(10, dial * 0.05)))).monospacedDigit().foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }
}

/// The modes as chips, an icon and a label in a capsule: the current one filled with the ink, warm for heat and cool for
/// cool, and quiet again while the thermostat is off. A row too wide for its tile tightens its chips, and only past that
/// drops their labels; a column's chips share the widest one's width, and a column too tall for its tile pairs them up.
struct ThermostatModeRow: View {
    struct Chip {
        var height: CGFloat
        var text: CGFloat
        var inset: CGFloat = 12
        var labelled = true

        var tighter: Chip { Chip(height: max(30, height - 4), text: max(12, text - 1), inset: 9) }
        var unlabelled: Chip { Chip(height: height, text: text, inset: height * 0.45, labelled: false) }
    }

    let device: Entity<Thermostat>
    var chip = Chip(height: 34, text: 14)
    var includeOff = false
    var axis = Axis.horizontal
    var spacing: CGFloat = 6
    let choose: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var modes: [String] { (includeOff && device.modes.contains("off") ? ["off"] : []) + device.modeOrder }

    var body: some View {
        if modes.count > 1 {
            ViewThatFits(in: axis == .horizontal ? .horizontal : [.horizontal, .vertical]) {
                row(chip, spacing: spacing)
                row(chip.tighter, spacing: min(spacing, 4))
                row(chip.tighter.unlabelled, spacing: min(spacing, 4))
                if axis == .vertical { pairs(chip.tighter.unlabelled) }
            }
            .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.16), value: device.mode)
            .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.16), value: device.off)
        }
    }

    private func row(_ chip: Chip, spacing: CGFloat) -> some View {
        let stack = axis == .horizontal ? AnyLayout(HStackLayout(spacing: spacing)) : AnyLayout(VStackLayout(spacing: spacing))
        return stack {
            ForEach(modes, id: \.self) { button($0, chip: chip, fills: axis == .vertical) }
        }
        .fixedSize(horizontal: axis == .vertical, vertical: false)
    }

    private func pairs(_ chip: Chip) -> some View {
        VStack(spacing: 4) {
            ForEach(Array(stride(from: 0, to: modes.count, by: 2)), id: \.self) { start in
                HStack(spacing: 4) {
                    ForEach(modes[start..<min(start + 2, modes.count)], id: \.self) { button($0, chip: chip, fills: true) }
                    if start + 1 == modes.count { Color.clear.frame(height: chip.height) }
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func button(_ mode: String, chip: Chip, fills: Bool) -> some View {
        let selected = device.mode == mode && (!device.off || mode == "off")
        return Button {
            Haptics.tap()
            if !selected { choose(mode) }
        } label: {
            HStack(spacing: chip.text * 0.4) {
                Image(systemName: ThermostatModes.symbols[mode] ?? "circle").font(.system(size: chip.text + 2))
                if chip.labelled { Text(mode.capitalized).font(.system(size: chip.text, weight: .medium)) }
            }
            .padding(.horizontal, chip.inset)
            .frame(maxWidth: fills ? .infinity : nil)
            .frame(height: chip.height)
            .symbolEffect(.breathe, isActive: selected && !reduceMotion && (mode == "heat" ? device.heating : mode == "cool" && device.cooling))
            .foregroundStyle(selected ? ["heat", "cool"].contains(mode) ? Color.white : ThermostatModes.paper : Color.secondary)
            .background(Capsule().fill(selected ? mode == "heat" ? ThermostatModes.warm : mode == "cool" ? ThermostatModes.cool : ThermostatModes.ink : Color.gray.opacity(0.1)))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: !fills, vertical: true)
        .accessibilityLabel(mode.capitalized)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
