import AppIntents
import SwiftUI
import WidgetKit

/// Runs a tile's action when its label is tapped: one tap, or two for anything that opens the home.
struct TileButton<Label: View>: View {
    let tile: WidgetTile
    @ViewBuilder let label: Label

    var body: some View {
        Group {
            switch tile.action {
            case .device(let device, let command, let sensitive):
                if sensitive {
                    Button(intent: ConfirmedActionIntent(device: device, action: .init(command))) { label }.accessibilityLabel(tile.accessibilityLabel)
                } else {
                    Button(intent: DeviceActionIntent(device: device, action: .init(command))) { label }.accessibilityLabel(tile.accessibilityLabel)
                }
            case .scene(let scene): Button(intent: SceneButtonIntent(scene: scene)) { label }.accessibilityLabel(tile.accessibilityLabel)
            case .none: label
            }
        }
        .buttonStyle(.plain)
    }
}

extension WidgetTile {
    var armed: Bool { armedUntil != nil }
    var actionWord: String { command?.actionWord ?? "Run" }
    var stateLine: String {
        if armed { return "Tap again to \(actionWord.lowercased())" }
        if case .thermostat(let reading) = style { return [reading.target.map { "\(Temperature.format($0))°" }, reading.status].compactMap(\.self).joined(separator: " · ") }
        return state
    }

    var accessibilityLabel: String {
        if armed { return "Tap again to \(actionWord.lowercased()) \(name)" }
        if case .device(_, let command, true) = action { return "\(command.actionWord) \(name), \(state)" }
        return "\(name), \(stateLine)"
    }
}

/// One accessory as a tile of the Hearth widget, laid out for the room its cell has: roomy, a short wide strip, or a
/// small square.
struct WidgetTileView: View {
    let tile: WidgetTile
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TileButton(tile: tile) {
            GeometryReader { proxy in
                let shape = TileShape(size: proxy.size)
                Group {
                    switch tile.style {
                    case .thermostat(let reading): ThermostatFace(reading: reading, shape: shape)
                    case .access(let since): AccessFace(tile: tile, since: since, shape: shape)
                    case .toggle, .scene: ToggleFace(tile: tile, shape: shape)
                    }
                }
                .padding(shape.padding)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
            .foregroundStyle(ink)
            .background { fill }
            .clipShape(ContainerRelativeShape())
            .contentShape(ContainerRelativeShape())
            .animation(.smooth(duration: 0.4), value: tile.armed)
            .animation(.smooth(duration: 0.4), value: tile.active)
        }
    }

    private var full: Bool { mode == .fullColor }
    private var lit: Bool { tile.active && full && tile.style == .toggle }
    /// Dark presets, such as a blind's graphite, light up as the dashboard's bright surface instead of their colour.
    private var bright: Bool { lit && ["graphite", "blue", "violet", "rose"].contains(tile.color) }

    private var ink: Color {
        if tile.armed && full { return .white }
        if bright { return .onInk }
        return lit ? .litInk : .primary
    }

    @ViewBuilder private var fill: some View {
        let rest = Color.primary.opacity(scheme == .dark ? 0.1 : 0.06)
        if tile.armed {
            Color.orange.opacity(full ? 1 : 0.35).widgetAccentable()
        } else if bright {
            Color.white.opacity(0.94)
        } else if lit {
            LinearGradient(colors: [Color.tile(tile.color).mix(with: .white, by: 0.35), Color.tile(tile.color)], startPoint: .top, endPoint: .bottom)
        } else if case .thermostat(let reading) = tile.style, let color = reading.color, full {
            ZStack { rest; color.opacity(scheme == .dark ? 0.3 : 0.2) }
        } else if tile.active && full, case .access = tile.style {
            ZStack { rest; Color.warm.opacity(scheme == .dark ? 0.28 : 0.18) }
        } else if tile.active {
            Color.primary.opacity(full ? 0.1 : 0.22).widgetAccentable()
        } else {
            rest
        }
    }
}

/// How much room a tile has, which picks its layout.
struct TileShape {
    let size: CGSize

    var roomy: Bool { size.height >= 96 }
    var big: Bool { size.height >= 200 && size.width >= 200 }
    var strip: Bool { !roomy && size.width >= 120 }
    var padding: CGFloat { roomy ? 12 : 9 }
    var inner: CGSize { CGSize(width: size.width - padding * 2, height: size.height - padding * 2) }
}

private struct TileSymbol: View {
    let tile: WidgetTile
    var size: CGFloat = 20

    var body: some View {
        Group {
            if let until = tile.armedUntil {
                CountdownRing(until: until).frame(width: size, height: size).transition(.scale.combined(with: .opacity))
            } else {
                Image(systemName: tile.symbol)
                    .symbolVariant(tile.active ? .fill : .none)
                    .contentTransition(.symbolEffect(.replace))
                    .font(.system(size: size, weight: .medium))
            }
        }
        .frame(height: size)
        .widgetAccentable()
    }
}

private struct TileText: View {
    let tile: WidgetTile
    let shape: TileShape

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(tile.name)
                .font((shape.big ? Font.title3 : shape.roomy ? .subheadline : .caption).weight(.semibold))
                .lineLimit(shape.roomy ? 2 : 1)
                .minimumScaleFactor(0.8)
            Text(tile.armed ? "Tap again" : tile.state)
                .font(shape.big ? .body : shape.roomy ? .footnote : .caption2)
                .fontWeight(tile.armed ? .semibold : .regular)
                .opacity(tile.armed ? 1 : 0.7)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.numericText())
                .invalidatableContent()
        }
    }
}

/// A light, switch, fan, blind or scene: the whole tile is the button.
private struct ToggleFace: View {
    let tile: WidgetTile
    let shape: TileShape

    var body: some View {
        if shape.strip {
            HStack(spacing: 10) {
                TileSymbol(tile: tile, size: 22).frame(width: 26)
                TileText(tile: tile, shape: shape)
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        } else if shape.roomy {
            VStack(alignment: .leading, spacing: 0) {
                TileSymbol(tile: tile, size: shape.big ? 40 : 26)
                Spacer(minLength: 4)
                TileText(tile: tile, shape: shape)
                if let level = tile.level, tile.active {
                    LevelBar(level: level / 100).padding(.top, 8)
                }
            }
        } else {
            SquareFace(tile: tile)
        }
    }
}

/// A lock, garage door, door or gate: its state, and the action a tap runs on the whole tile.
private struct AccessFace: View {
    let tile: WidgetTile
    let since: Date?
    let shape: TileShape

    var body: some View {
        if shape.roomy {
            VStack(alignment: .leading, spacing: 0) {
                AccessSymbol(tile: tile, size: shape.big ? 40 : 26)
                Spacer(minLength: 4)
                Text(tile.name).font((shape.big ? Font.title3 : .subheadline).weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                AccessState(tile: tile, since: since).font(shape.big ? .body : .footnote).opacity(0.75)
                Spacer(minLength: 6)
                pill(height: shape.big ? min(72, shape.inner.height * 0.28) : min(44, max(32, shape.inner.height * 0.32)))
            }
        } else if shape.strip {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    AccessSymbol(tile: tile, size: 18)
                    Spacer(minLength: 0)
                    Text(tile.name).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    AccessState(tile: tile, since: since).font(.caption2).opacity(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                pill(height: nil).frame(width: max(56, shape.inner.width * 0.46))
            }
        } else {
            SquareFace(tile: tile)
        }
    }

    @ViewBuilder private func pill(height: CGFloat?) -> some View {
        if let command = tile.command {
            VStack(spacing: 3) {
                if let until = tile.armedUntil {
                    CountdownRing(until: until).frame(width: 16, height: 16)
                    Text(height == nil ? "Tap again" : "Tap to \(tile.actionWord.lowercased())")
                } else {
                    Image(systemName: command.pillSymbol)
                    Text(tile.actionWord)
                }
            }
            .font((shape.big ? Font.body : .footnote).weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, maxHeight: height ?? .infinity)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tile.armed ? Color.white.opacity(0.22) : Color.primary.opacity(0.09)))
            .transition(.blurReplace)
        }
    }
}

/// A tile in a small square: its symbol, with its state beside it when it fits, and its name below in up to two lines.
private struct SquareFace: View {
    let tile: WidgetTile

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 2) {
                TileSymbol(tile: tile, size: 18)
                Spacer(minLength: 2)
                if !tile.armed {
                    ViewThatFits(in: .horizontal) {
                        Text(tile.state).font(.caption2.weight(.medium)).opacity(0.75).fixedSize().contentTransition(.numericText()).invalidatableContent()
                        Color.clear.frame(width: 0, height: 0)
                    }
                }
            }
            Spacer(minLength: 2)
            Text(tile.name).font(.caption.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.75)
        }
    }
}

/// The lock's or door's symbol, which stays put while the action area counts down.
private struct AccessSymbol: View {
    let tile: WidgetTile
    let size: CGFloat

    var body: some View {
        Image(systemName: tile.symbol).font(.system(size: size, weight: .medium)).contentTransition(.symbolEffect(.replace)).widgetAccentable()
    }
}

private extension DeviceCommand {
    var pillSymbol: String {
        switch self {
        case .lock(let locked): locked ? "lock.fill" : "lock.open.fill"
        case .cover(let action): action == "open" ? "arrow.up" : action == "stop" ? "stop.fill" : "arrow.down"
        default: "power"
        }
    }
}

/// "Closed", or "Open 12 min" while it stays open and the time fits.
private struct AccessState: View {
    let tile: WidgetTile
    let since: Date?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if tile.active, let since, !["Opening", "Closing", "Locking", "Unlocking"].contains(tile.state) {
                Text("\(tile.state) \(Text(.currentDate, format: .offset(to: since, allowedFields: [.second, .minute, .hour, .day], maxFieldCount: 1, sign: .never)))")
            }
            Text(tile.state)
        }
        .lineLimit(1)
        .contentTransition(.interpolate)
        .invalidatableContent()
    }
}

/// The dashboard's thermostat without its dial: the target in large digits, tinted by its mode, with minus and plus.
private struct ThermostatFace: View {
    let reading: ClimateReading
    let shape: TileShape

    var body: some View {
        if shape.roomy {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(reading.name).font((shape.big ? Font.title3 : .subheadline).weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    ModeSymbol(reading: reading).font(shape.big ? .title3 : .subheadline)
                }
                Spacer(minLength: 0)
                TargetDegrees(reading: reading, size: min(shape.big ? 84 : 46, shape.inner.height * 0.3))
                Text([reading.status, reading.indoor].compactMap(\.self).joined(separator: " · "))
                    .font(shape.big ? .body : .caption).opacity(0.7).lineLimit(1).minimumScaleFactor(0.75)
                    .contentTransition(.numericText())
                Spacer(minLength: 6)
                steps(height: shape.big ? min(72, shape.inner.height * 0.26) : min(44, max(30, shape.inner.height * 0.28)))
            }
        } else if shape.strip {
            HStack(spacing: 6) {
                step(warmer: false).frame(width: 40)
                VStack(spacing: 0) {
                    TargetDegrees(reading: reading, size: min(28, shape.inner.height * 0.5))
                    Text(reading.target == nil ? reading.status : reading.name).font(.caption2).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                step(warmer: true).frame(width: 40)
            }
        } else {
            VStack(spacing: 4) {
                HStack(spacing: 3) {
                    TargetDegrees(reading: reading, size: min(24, shape.inner.height * 0.4))
                    ModeSymbol(reading: reading).font(.caption2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                steps(height: min(30, shape.inner.height * 0.45))
            }
        }
    }

    private func steps(height: CGFloat) -> some View {
        HStack(spacing: 6) {
            step(warmer: false)
            step(warmer: true)
        }
        .frame(height: height)
    }

    @ViewBuilder private func step(warmer: Bool) -> some View {
        let face = Image(systemName: warmer ? "plus" : "minus")
            .font(.system(size: shape.big ? 24 : 15, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.1)))
            .contentShape(Rectangle())
        if reading.canStep(warmer: warmer) {
            Button(intent: ThermostatStepIntent(thermostat: reading.item, warmer: warmer)) { face }
                .buttonStyle(.plain)
                .accessibilityLabel(warmer ? "Warmer" : "Cooler")
        } else {
            face.opacity(0.35).accessibilityHidden(true)
        }
    }
}

private struct ModeSymbol: View {
    let reading: ClimateReading
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Image(systemName: reading.symbol)
            .foregroundStyle(mode == .fullColor ? AnyShapeStyle(reading.color ?? .secondary) : AnyShapeStyle(.primary))
            .widgetAccentable()
    }
}

/// The target, or the room's reading while the thermostat is off, with the degree hung off the digits.
private struct TargetDegrees: View {
    let reading: ClimateReading
    let size: CGFloat

    var body: some View {
        let value = reading.target ?? reading.current
        HStack(alignment: .top, spacing: 0) {
            Text(value.map(Temperature.format) ?? "--")
                .font(.system(size: size, weight: .regular, design: .rounded).monospacedDigit())
                .contentTransition(.numericText(value: value ?? 0))
                .invalidatableContent()
            Text("°").font(.system(size: size * 0.5, weight: .regular)).opacity(0.6)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .opacity(reading.target == nil ? 0.5 : 1)
        .animation(.smooth(duration: 0.45), value: value)
        .accessibilityLabel(reading.target.map { "Set to \(Temperature.format($0)) degrees" } ?? reading.status)
    }
}

/// A light's brightness, a fan's speed or a blind's position as a thin bar.
struct LevelBar: View {
    let level: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule().fill(Color.primary.opacity(0.75)).frame(width: max(5, proxy.size.width * min(1, max(0, level)))).widgetAccentable()
            }
        }
        .frame(height: 5)
        .animation(.smooth(duration: 0.5), value: level)
    }
}
