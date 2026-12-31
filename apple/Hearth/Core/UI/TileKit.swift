import SwiftUI

/// How a tile is lit: the shared surface at rest, a bright surface when on, or a light's own glow.
enum TileTone: Equatable {
    case rest
    case on
    case lit(Color)

    var primary: Color {
        switch self {
        case .rest: Color.primary
        case .on: .onInk
        case .lit(let tint): Color.litInk.mix(with: tint, by: 0.1)
        }
    }

    var secondary: Color {
        switch self {
        case .rest: Color.primary.opacity(0.78)
        case .on: Color.onInk.opacity(0.7)
        case .lit(let tint): Color.litInk.mix(with: tint, by: 0.1).opacity(0.8)
        }
    }

    /// A state that needs no attention, such as locked or closed, in a colour that reads on this surface.
    var calm: Color { self == .rest ? Color(hex: "#6fd6a4") : Color(hex: "#1d8655") }

    /// A state worth a look, such as unlocked or open, in Activity's warning tone, deepened on a bright surface.
    var warning: Color { self == .rest ? .activityWarning : Color(hex: "#b25d00") }

    static func litGradient(_ tint: Color) -> LinearGradient {
        LinearGradient(colors: [Color(hex: "#fdf6e0").mix(with: tint, by: 0.58), Color(hex: "#ecdcb4").mix(with: tint, by: 0.8)], startPoint: .top, endPoint: .bottom)
    }
}

/// The one type scale every device tile reads in: its icon top-left, then its name, then its state, sized for the tile's
/// shape and a step larger on a regular-width screen.
struct TileType {
    enum Shape { case small, tall, wide, large }

    let shape: Shape
    let regular: Bool

    init(_ size: TileSize, regular: Bool) {
        shape = size.rows == 1 ? size.columns == 1 ? .small : .wide : size.columns == 1 ? .tall : .large
        self.regular = regular
    }

    private var step: CGFloat { regular ? 1 : 0 }

    var icon: CGFloat {
        switch shape {
        case .small: 22 + 2 * step
        case .tall: 24 + 2 * step
        case .wide: 20 + 2 * step
        case .large: 28 + 4 * step
        }
    }

    var badge: CGFloat { shape == .large ? 48 + 4 * step : 40 + 4 * step }

    var nameSize: CGFloat {
        switch shape {
        case .small: 14 + step
        case .tall, .wide: 15 + step
        case .large: 17 + 2 * step
        }
    }

    var stateSize: CGFloat {
        switch shape {
        case .small, .wide: 13 + step
        case .tall: 14 + step
        case .large: 15 + 2 * step
        }
    }

    var name: Font { .system(size: nameSize, weight: .semibold) }
    var state: Font { .system(size: stateSize) }

    var padding: CGFloat {
        switch shape {
        case .small: 11 + step
        case .tall, .wide: 14
        case .large: 16 + 2 * step
        }
    }
}

/// A device tile's name over its room and state, leading, in its `TileType`. The state alone takes `stateColor`, and stands
/// alone as a placeholder while the device is unknown.
struct TileCaption: View {
    let name: String
    var room: String?
    var state: String?
    let type: TileType
    let ink: TileTone
    var stateColor: Color?
    @Environment(\.tileUnknown) private var unknown

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(type.name).foregroundStyle(ink.primary).wordLines(name, type.shape == .wide ? 1 : 2).contentTransition(.opacity)
            ViewThatFits(in: .horizontal) {
                line(room: unknown ? nil : room)?.fixedSize()
                line(room: nil)?.minimumScaleFactor(0.8)
            }
            .font(type.state)
            .foregroundStyle(ink.secondary)
            .lineLimit(1)
            .contentTransition(.opacity)
            .tileValue()
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The line under the name; the room is dropped before the state would be cut.
    private func line(room: String?) -> Text? {
        let state = state.flatMap { $0.isEmpty ? nil : Text($0).foregroundStyle(stateColor ?? ink.secondary) }
        switch (room.flatMap { $0.isEmpty ? nil : $0 }, state) {
        case (let room?, let state?): return Text("\(room) · \(state)")
        case (let room?, nil): return Text(room)
        case (nil, let state?): return state
        case (nil, nil): return nil
        }
    }
}

enum Tiles {
    static let radius = Radius.card
    static let shape = Radius.card(radius)
    @MainActor static var spring: Animation { Motion.reduced(Motion.spring) }
    static var fade: Animation { Motion.fade }
}

/// The surface every tile wears: at rest, material and tint faded together by the chosen opacity down to a hairline edge; lit,
/// glass with what lights it drawn on the glass beneath the content.
struct TileSurface: ViewModifier {
    var tone: TileTone
    /// A small dimmable light fills from the bottom to its brightness instead of lighting whole.
    var fill: Double?
    /// Fills from the leading edge instead, for a wide tile.
    var across = false
    /// Points at the top the fill never reaches, so a control set there stays off the level.
    var reserve: CGFloat = 0
    var radius = Tiles.radius
    @Environment(\.colorScheme) private var scheme
    @AppStorage(TileStyle.key) private var style = TileStyle.frosted
    @AppStorage(TileStyle.opacityKey) private var opacity = 0.0
    @Environment(\.tilePreview) private var preview

    private var strength: Double { TileStyle.blur(style.shown(opacity)) }

    func body(content: Content) -> some View {
        let shape = Radius.card(radius)
        return content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background { surface.animation(Tiles.fade, value: fill).animation(Tiles.fade, value: tone) }
            .clipShape(shape)
            .glassEffect(tone == .rest || preview ? .identity : style == .clear ? .clear : .regular, in: shape)
            .overlay { if tone == .rest { shape.strokeBorder(Color.primary.opacity(0.08 + 0.1 * (1 - strength)), lineWidth: 1) } }
            .contentShape(shape)
    }

    @ViewBuilder private var surface: some View {
        switch (tone, fill) {
        case (.lit(let tint), let fill?):
            GeometryReader { proxy in
                if across {
                    TileTone.litGradient(tint)
                        .frame(width: proxy.size.width * fill)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TileTone.litGradient(tint)
                        .frame(height: (proxy.size.height - reserve) * fill)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        case (.lit(let tint), nil):
            TileTone.litGradient(tint)
        case (.on, _):
            LinearGradient(colors: [.white, Color(white: 0.93)], startPoint: .top, endPoint: .bottom)
                .overlay {
                    Radius.card(radius).strokeBorder(LinearGradient(colors: [.white, Color.black.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                }
        case (.rest, _) where preview:
            Color(uiColor: .secondarySystemBackground)
        case (.rest, _):
            ZStack {
                Rectangle().fill(style == .clear ? .ultraThinMaterial : .regularMaterial).opacity(strength)
                Color(uiColor: .systemBackground).opacity(style.tint(style.shown(opacity), dark: scheme == .dark))
            }
        }
    }
}

extension View {
    func tileSurface(_ tone: TileTone, fill: Double? = nil, across: Bool = false, reserve: CGFloat = 0, radius: CGFloat = Tiles.radius) -> some View {
        modifier(TileSurface(tone: tone, fill: fill, across: across, reserve: reserve, radius: radius))
    }

    /// A panel of rows on the wallpaper. It holds content rather than controls, so it is frosted material, not glass.
    func panel(_ radius: CGFloat = Radius.card) -> some View {
        background { Frost(shape: Radius.card(radius)) }
    }
}

/// Frosted material, whitened in light mode so a dark wallpaper does not grey the rows on it.
struct Frost<S: Shape>: View {
    var shape: S
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        shape.fill(.regularMaterial).overlay(shape.fill(Color.white.opacity(scheme == .light ? 0.45 : 0)))
    }
}

/// Set while a finger drags a level or a tile, so the dashboard holds still under it. `dimming` marks a level drag and
/// `holding` a press and hold to open the home, which the dashboard's hold to edit then leaves alone. `scrolling` is set
/// while the dashboard moves, which camera tiles wait out before starting live video.
@MainActor
@Observable
final class ScrollLock {
    var locked = false
    var dimming = false
    var holding = false
    var scrolling = false
}

/// A closure in the environment that compares equal to any other, so setting it never re-renders the views that read it.
struct EnvironmentAction<Input>: Equatable {
    let perform: @MainActor (Input) -> Void

    init(_ perform: @escaping @MainActor (Input) -> Void) { self.perform = perform }

    @MainActor func callAsFunction(_ input: Input) { perform(input) }

    static func == (_: Self, _: Self) -> Bool { true }
}

/// One `EnvironmentAction` for the life of the view that owns it, running the closure from that view's latest body. A new
/// action on every redraw would redraw every view that reads it.
@MainActor
final class StableAction<Input> {
    private var perform: (Input) -> Void = { _ in }
    private lazy var action = EnvironmentAction<Input> { [unowned self] in perform($0) }

    func callAsFunction(_ perform: @escaping (Input) -> Void) -> EnvironmentAction<Input> {
        self.perform = perform
        return action
    }
}

extension EnvironmentValues {
    /// Set on a tile whose device has not reported since launch.
    @Entry var tileUnknown = false
    @Entry var openTile = EnvironmentAction<String> { _ in }
    @Entry var tileNamespace: Namespace.ID?
    @Entry var scrollLock: ScrollLock?
    @Entry var startEditing = EnvironmentAction<String> { _ in }
    @Entry var tilesEditing = false
    @Entry var tilePreview = false
}

/// Where a tile draws its level as a vertical slider: the whole tile below `top`, or a strip `width` wide at its trailing
/// edge, `inset` in from the tile's edges. The strip is a pill the finger aims at, so a drag on it moves the level at once;
/// a whole tile waits for the finger to rest first, or the page could not scroll past it.
enum LevelTrack: Equatable {
    case whole(top: CGFloat)
    case trailing(width: CGFloat, inset: CGFloat)

    func frame(in size: CGSize) -> CGRect {
        switch self {
        case .whole(let top): CGRect(x: 0, y: top, width: size.width, height: max(1, size.height - top))
        case .trailing(let width, let inset): CGRect(x: size.width - inset - width, y: inset, width: width, height: max(1, size.height - inset * 2))
        }
    }

    var grabs: Bool {
        if case .trailing = self { true } else { false }
    }
}

/// Tap to act. With a level, a drag sideways anywhere sets it, right to brighten, and one along its `track` moves it along
/// the track, at once on a pill and after resting a moment on a whole tile; other drags and flicks scroll the page. Holding
/// still is left to the dashboard, which starts editing, so `onHold` (the tile's controls) is reached by VoiceOver and by
/// whatever button the tile draws.
struct TileGesture: ViewModifier {
    var onTap: (() -> Void)?
    var onHold: (() -> Void)?
    var level: Double = 0
    var draft: Binding<Double?>?
    var onLevel: ((Double) -> Void)?
    var track: LevelTrack?

    @State private var from: Double?
    @State private var size = CGSize(width: 1, height: 1)
    @Environment(\.scrollLock) private var lock
    @Environment(\.tilesEditing) private var editing

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onTapGesture { if !editing { onTap?() } }
            .gesture(LevelPan(enabled: onLevel != nil && !editing, track: track?.frame(in: size), grabs: track?.grabs == true, changed: dim, ended: dimmed))
            .onChange(of: editing) { reset() }
            .haptic(.selection, trigger: draft?.wrappedValue.map { Int($0 / 10) }, when: { $0 != nil && $1 != nil })
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
            .accessibilityAction { onTap?() }
            .accessibilityAction(named: "Show controls") { onHold?() }
    }

    private func dim(_ axis: LevelPan.Axis, _ translation: CGSize) {
        guard !editing else { return }
        let start = from ?? level
        if from == nil {
            from = start
            lock?.locked = true
            lock?.dimming = true
        }
        let change = axis == .vertical ? -translation.height / (track?.frame(in: size).height ?? size.height) : translation.width / max(1, size.width)
        draft?.wrappedValue = min(100, max(0, (start + change * 100).rounded()))
    }

    private func dimmed() {
        if from != nil, !editing, let value = draft?.wrappedValue, let onLevel { onLevel(value) }
        reset()
    }

    private func reset() {
        if from != nil, !editing { lock?.locked = false }
        lock?.dimming = false
        from = nil
    }
}

/// A tile's reading or state, drawn as a placeholder while its device is unknown and faded into the real one once it reports.
private struct TileValue: ViewModifier {
    @Environment(\.tileUnknown) private var unknown

    func body(content: Content) -> some View {
        content
            .redacted(reason: unknown ? .placeholder : [])
            .opacity(unknown ? 0.6 : 1)
            .animation(Tiles.fade, value: unknown)
    }
}

extension Device {
    /// How a tile draws a device not heard from since launch: reachable and at rest, so nothing reads on, open, unlocked or
    /// unavailable from a guess.
    var placeholder: Device {
        func resting<S>(_ entity: Entity<S>, _ change: (inout S) -> Void = { _ in }) -> Entity<S> {
            var entity = entity
            entity.base.available = true
            change(&entity.fields)
            return entity
        }
        switch self {
        case .light(let e): return .light(resting(e) { $0.on = false })
        case .switch(let e): return .switch(resting(e) { $0.on = false })
        case .fan(let e): return .fan(resting(e) { $0.on = false })
        case .thermostat(let e): return .thermostat(resting(e) { $0.mode = "off"; $0.action = nil; $0.current = nil; $0.target = nil; $0.humidity = nil })
        case .lock(let e): return .lock(resting(e) { $0.state = "unknown" })
        case .cover(let e): return .cover(resting(e) { $0.state = "unknown"; $0.position = nil })
        case .binarySensor(let e): return .binarySensor(resting(e) { $0.active = false })
        case .sensor(let e): return .sensor(resting(e) { $0.value = nil })
        case .event(let e): return .event(resting(e))
        case .scene(let e): return .scene(resting(e))
        case .person(let e): return .person(resting(e))
        case .vacuum(let e): return .vacuum(resting(e))
        case .alarm(let e): return .alarm(resting(e))
        case .todo(let e): return .todo(resting(e))
        case .mediaPlayer(let e): return .mediaPlayer(resting(e))
        case .other(let kind, var base):
            base.available = true
            return .other(kind: kind, base)
        }
    }
}

extension View {
    /// A tile's reading or state, shown as a placeholder while its device is unknown.
    func tileValue() -> some View { modifier(TileValue()) }

    /// Lets a tile's words wrap onto `lines` only between them: a single word shrinks to fit rather than breaking with a hyphen.
    func wordLines(_ text: String, _ lines: Int) -> some View {
        lineLimit(text.contains(" ") ? lines : 1).minimumScaleFactor(0.7)
    }
}

extension View {
    func tileGesture(onTap: (() -> Void)?, onHold: (() -> Void)?, level: Double = 0, draft: Binding<Double?>? = nil, onLevel: ((Double) -> Void)? = nil, track: LevelTrack? = nil) -> some View {
        modifier(TileGesture(onTap: onTap, onHold: onHold, level: level, draft: draft, onLevel: onLevel, track: track))
    }

    @ViewBuilder func zoomSource(_ id: String, _ namespace: Namespace.ID?) -> some View {
        if let namespace { matchedTransitionSource(id: id, in: namespace) } else { self }
    }
}

/// A press that sinks a little and dims, for buttons drawn as their own content.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Motion.fade, value: configuration.isPressed)
    }
}

/// The round badge behind a card's icon.
struct TileBadge: View {
    var symbol: String
    var tone: TileTone
    var tint: Color
    var size: CGFloat = 40
    /// Overrides the icon's colour, for a state that reads in its own, such as a lock's.
    var color: Color?

    var body: some View {
        Image(systemName: symbol)
            .resizable()
            .symbolRenderingMode(.monochrome)
            .scaledToFit()
            .foregroundStyle(color ?? (tone == .rest ? tone.secondary : tone == .on ? tint : tone.primary))
            .contentTransition(.opacity)
            .frame(width: size * 0.48, height: size * 0.48)
            .frame(width: size, height: size)
            .background(Circle().fill((color ?? (tone == .rest ? Color.primary : tint)).opacity(tone == .rest ? 0.1 : 0.16)))
    }
}
