import SwiftUI

/// Lights, switches, and fans: tap to switch, drag a slider along it or any tile sideways to dim, and a light with colour
/// opens its controls from the swatch in its corner, as on the web.
struct ToggleTile: View {
    let tile: Tile
    let device: Device
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var draft: Double?
    @State private var error: String?
    @State private var iconCenter: CGPoint?

    private var style: (icon: String, color: String) { TileIcons.defaultStyle(device) }
    private var icon: String { tile.icon ?? style.icon }
    private var level: Double { draft ?? device.level }
    private var on: Bool { draft.map { $0 > 0 } ?? device.isOn }
    private var adjustable: Bool { device.hasLevel && device.available }
    private var spinning: Bool { TileIcons.spins(icon) && on && device.available && !reduceMotion }
    private var spin: SymbolEffectOptions { .repeat(.continuous).speed(device.hasLevel ? 0.5 + level / 100 : 1) }

    private var tint: Color {
        if case .light(let light) = device, light.colorMode == "color", let color = Color.light(light.color) { return color }
        return Color.tile(tile.color ?? style.color)
    }

    private var tone: TileTone {
        guard on, device.available else { return .rest }
        if case .light = device { return .lit(tint) }
        let slider = tile.size == TileSize(1, 2)
        return tile.options.flag("glow") || slider ? TileTone.lit(tint) : TileTone.on
    }

    private var fill: Double? {
        let sliding = tile.size == TileSize(1, 2) && adjustable
        let small = (tile.size == TileSize(1, 1) || wide) && adjustable && device.kind == "light"
        return sliding || small ? level / 100 : nil
    }

    private var wide: Bool { tile.size.rows == 1 && tile.size.columns >= 2 }

    private var room: String? { tile.options.flag("hideRoom") ? nil : device.room }
    private var status: String? { draft.map { "\(Int($0))%" } ?? (tile.options.flag("hideStatus") ? nil : adjustable && on ? "\(Int(level))%" : device.state.text) }

    private var colored: Bool {
        guard case .light(let light) = device else { return false }
        return (light.supportsColor || light.temperatureRange != nil) && device.available && tile.size != TileSize(1, 1)
    }

    /// A tall slider keeps its swatch's row clear of the fill.
    private var reserve: CGFloat { tile.size == TileSize(1, 2) && colored ? 52 : 0 }

    /// The slider a drag moves at once: the whole of a tall slider or a lit small light, or a large tile's level pill.
    private var track: LevelTrack? {
        guard adjustable else { return nil }
        switch (tile.size.columns, tile.size.rows) {
        case (1, 2): return .whole(top: reserve)
        case (2, 2): return .trailing(width: 80, inset: 4)
        case (1, 1) where fill != nil && on && level > 0: return .whole(top: 0)
        default: return nil
        }
    }

    private var levelAction: ((Double) -> Void)? {
        guard adjustable else { return nil }
        return { commit($0) }
    }

    var body: some View {
        content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .overlay(alignment: tile.size.rows == 1 ? .trailing : .topTrailing) { if tile.size != TileSize(2, 2) || !adjustable { swatch.padding(12) } }
            .animation(Motion.snappy, value: on)
            .tileSurface(tone, fill: tile.size == TileSize(2, 2) ? nil : fill, across: wide, reserve: reserve)
            .opacity(device.available ? 1 : 0.55)
            .tileGesture(onTap: toggle, onHold: { open(tile.id) }, level: device.level, draft: $draft, onLevel: levelAction, track: track)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(device.name), \(device.state.text)")
            .accessibilityAdjustableAction { direction in
                guard adjustable else { return }
                commit(min(100, max(0, level + (direction == .increment ? 10 : -10))))
            }
    }

    private var type: TileType { TileType(tile.size, regular: sizeClass == .regular) }
    private var name: String { tile.label ?? device.name }
    private var levelText: String { level == 0 ? "Off" : "\(Int(level))%" }

    @ViewBuilder private var content: some View {
        switch (tile.size.columns, tile.size.rows) {
        case (1, 1):
            SplitLabels(fill: fill ?? 1, empty: .rest, filled: tone) { ink, lit in
                VStack(alignment: .leading, spacing: 0) {
                    symbol(type.icon, ink: iconInk(lit)).reportsCenter(to: $iconCenter)
                    Spacer(minLength: 4)
                    TileCaption(name: name, state: error ?? status, type: type, ink: ink, stateColor: error == nil ? nil : .red)
                }
                .padding(type.padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        case (1, 2) where adjustable:
            SplitLabels(fill: level / 100, reserve: reserve, empty: .rest, filled: tone) { ink, lit in
                VStack(alignment: .leading, spacing: 0) {
                    symbol(type.icon, ink: iconInk(lit)).reportsCenter(to: $iconCenter)
                    Spacer(minLength: 4)
                    Text(name).font(type.name).wordLines(name, 2)
                        .transaction { $0.animation = nil }
                    Text(levelText)
                        .font(type.state)
                        .foregroundStyle(ink.secondary)
                        .contentTransition(.numericText(value: level))
                        .tileValue()
                }
                .foregroundStyle(ink.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(type.padding)
            }
        case (2, 2) where adjustable:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        symbol(type.icon)
                        Spacer(minLength: 0)
                        swatch
                    }
                    Spacer(minLength: 4)
                    TileCaption(name: name, room: error == nil ? room : nil, state: error ?? status, type: type, ink: tone, stateColor: error == nil ? nil : .red)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(type.padding - 12)
                LevelPill(level: level, tone: tone)
                    .frame(width: 64)
            }
            .padding(12)
        case (_, 1):
            SplitLabels(fill: fill ?? 1, across: true, empty: .rest, filled: tone) { ink, lit in
                wideContent(ink: ink, badge: iconInk(lit))
            }
        default:
            VStack(alignment: .leading, spacing: 0) {
                symbol(type.icon)
                Spacer(minLength: 4)
                TileCaption(name: name, room: error == nil ? room : nil, state: error ?? status, type: type, ink: tone, stateColor: error == nil ? nil : .red)
            }
            .padding(type.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func wideContent(ink: TileTone, badge badgeInk: TileTone) -> some View {
        HStack(spacing: 12) {
            badge(badgeInk).reportsCenter(to: $iconCenter)
            TileCaption(name: name, room: error == nil ? room : nil, state: error ?? status, type: type, ink: ink, stateColor: error == nil ? nil : .red)
        }
        .padding(.leading, type.padding)
        .padding(.trailing, colored ? 52 : type.padding)
    }

    /// The icon takes one ink, the fill's when its centre sits on the fill, rather than being cut at the line.
    private func iconInk(_ lit: (CGPoint) -> Bool) -> TileTone {
        guard let iconCenter else { return tone }
        return lit(iconCenter) ? tone : .rest
    }

    /// A coloured or tunable light carries a ringed dot of its colour, a rainbow while it has none, which opens its controls.
    /// It is drawn inside the tile's surface: on top of a lit tile's glass it would be blurred by the glass beside it.
    @ViewBuilder private var swatch: some View {
        if case .light(let light) = device, colored {
            let shown: Color? = !light.on ? nil : light.colorMode == "color" ? Color.light(light.color) : light.colorMode == "white" ? light.temperature.map(LightColor.kelvin) : nil
            Button { open(tile.id) } label: {
                Circle()
                    .fill(shown.map(AnyShapeStyle.init) ?? AnyShapeStyle(AngularGradient(colors: [Color(hex: "#ff5f6d"), Color(hex: "#ffc371"), Color(hex: "#a8ff78"), Color(hex: "#3ad1ff"), Color(hex: "#8b5cf6"), Color(hex: "#ff5f6d")], center: .center)))
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.12)))
                    .frame(width: 14, height: 14)
                    .padding(3)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                    .frame(width: 32, height: 32)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Colour and brightness for \(device.name)")
        }
    }

    private func symbol(_ size: CGFloat, ink: TileTone? = nil) -> some View {
        let ink = ink ?? tone
        return Image(systemName: TileIcons.symbol(icon))
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(iconColor(ink))
            .contentTransition(.opacity)
            .symbolVariant(on ? .fill : .none)
            .symbolEffect(.rotate, options: spin, isActive: spinning)
    }

    /// Off, the icon is quiet; on, it wears the tile's colour the way Home tints an icon, except a switch left uncoloured,
    /// which reads neutral on its white tile.
    private func iconColor(_ ink: TileTone) -> Color {
        guard on else { return TileTone.rest.secondary }
        if case .lit = ink { return ink.primary }
        return neutral && ink == .on ? Color.onInk : tint
    }

    private var neutral: Bool { device.kind == "switch" && tile.color == nil }

    private func badge(_ ink: TileTone) -> some View {
        TileBadge(symbol: TileIcons.symbol(icon), tone: ink, tint: neutral ? Color.onInk : tint, size: type.badge, color: ink == .rest ? on ? tint : TileTone.rest.secondary : nil)
            .symbolVariant(on ? .fill : .none)
            .symbolEffect(.rotate, options: spin, isActive: spinning)
    }

    private func toggle() {
        guard let command = device.tapCommand else { return }
        Haptics.tap()
        run(command)
    }

    private func commit(_ value: Double) {
        draft = value
        let command: DeviceCommand = device.kind == "fan" ? .fanSpeed(value) : value == 0 ? .power(false) : .brightness(value)
        run(command)
    }

    private func run(_ command: DeviceCommand) {
        Task {
            do {
                try await store.send(device, command)
                error = nil
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            draft = nil
        }
    }
}

enum SplitLabelsSpace {
    static let name = "splitLabels"
}

private extension View {
    func reportsCenter(to center: Binding<CGPoint?>) -> some View {
        onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .named(SplitLabelsSpace.name))
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center.wrappedValue = $0 }
    }
}

/// A level's words drawn twice and cut at the fill line, so they read over the empty part and the fill alike. The content
/// also gets whether a point in the tile sits on the fill, to ink something that should not be cut.
struct SplitLabels<Content: View>: View {
    var fill: Double
    var reserve: CGFloat = 0
    /// Fills from the leading edge instead of the bottom, as `tileSurface(across:)` does.
    var across = false
    var empty: TileTone
    var filled: TileTone
    @ViewBuilder var content: (TileTone, (CGPoint) -> Bool) -> Content

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if across {
                let line = size.width * fill
                let lit = { (point: CGPoint) in point.x <= line }
                HStack(spacing: 0) {
                    content(filled, lit).frame(width: size.width, height: size.height).frame(width: max(0, line), alignment: .leading).clipped()
                    content(empty, lit).frame(width: size.width, height: size.height).frame(width: max(0, size.width - line), alignment: .trailing).clipped()
                }
                .animation(Tiles.spring, value: fill)
            } else {
                let line = reserve + (size.height - reserve) * (1 - fill)
                let lit = { (point: CGPoint) in point.y >= line }
                VStack(spacing: 0) {
                    content(empty, lit).frame(width: size.width, height: size.height).frame(height: max(0, line), alignment: .top).clipped()
                    content(filled, lit).frame(width: size.width, height: size.height).frame(height: max(0, size.height - line), alignment: .bottom).clipped()
                }
                .animation(Tiles.spring, value: fill)
            }
        }
        .coordinateSpace(.named(SplitLabelsSpace.name))
    }
}

/// The level beside a large tile: a rounded track that fills from the bottom.
struct LevelPill: View {
    var level: Double
    var tone: TileTone

    var body: some View {
        GeometryReader { proxy in
            let shape = RoundedRectangle(cornerRadius: Tiles.radius - 12, style: .continuous)
            ZStack(alignment: .bottom) {
                shape.fill(tone == .rest ? Color.primary.opacity(0.08) : Color.white.opacity(0.28))
                shape.fill(tone == .rest ? Color.primary.opacity(0.12) : Color.white.opacity(0.62))
                    .frame(height: proxy.size.height * level / 100)
            }
            .clipShape(shape)
            .animation(Tiles.spring, value: level)
        }
    }
}
