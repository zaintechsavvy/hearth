import SwiftUI

/// How a tile is lit: the shared glass at rest, a bright surface when on, or a light's own glow.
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
        case .rest: Color.secondary
        case .on: Color.onInk.opacity(0.6)
        case .lit(let tint): Color.litInk.mix(with: tint, by: 0.1).opacity(0.72)
        }
    }

    static func litGradient(_ tint: Color) -> LinearGradient {
        LinearGradient(colors: [Color(hex: "#fdf6e0").mix(with: tint, by: 0.58), Color(hex: "#ecdcb4").mix(with: tint, by: 0.8)], startPoint: .top, endPoint: .bottom)
    }
}

enum Tiles {
    static let radius = Radius.card
    static let shape = Radius.card(radius)
    @MainActor static var spring: Animation { Motion.reduced(Motion.spring) }
    static var fade: Animation { Motion.fade }
}

/// The glass every tile wears, with what lights it drawn on the glass beneath the content.
struct TileSurface: ViewModifier {
    var tone: TileTone
    /// A small dimmable light fills from the bottom to its brightness instead of lighting whole.
    var fill: Double?
    /// Points at the top the fill never reaches, so a control set there stays off the level.
    var reserve: CGFloat = 0
    @Environment(\.colorScheme) private var scheme
    @AppStorage(TileStyle.key) private var style = TileStyle.frosted
    @AppStorage(TileStyle.opacityKey) private var opacity = 0.0

    func body(content: Content) -> some View {
        content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background { surface.animation(Tiles.fade, value: fill).animation(Tiles.fade, value: tone) }
            .clipShape(Tiles.shape)
            .glassEffect(style == .clear ? .clear : .regular, in: Tiles.shape)
            .contentShape(Tiles.shape)
    }

    @ViewBuilder private var surface: some View {
        switch (tone, fill) {
        case (.lit(let tint), let fill?):
            GeometryReader { proxy in
                TileTone.litGradient(tint)
                    .frame(height: (proxy.size.height - reserve) * fill)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        case (.lit(let tint), nil):
            TileTone.litGradient(tint)
        case (.on, _):
            LinearGradient(colors: scheme == .dark ? [Color(white: 0.95).opacity(0.95), Color(white: 0.84).opacity(0.9)] : [Color.white.opacity(0.97), Color(white: 0.96).opacity(0.92)], startPoint: .top, endPoint: .bottom)
        case (.rest, _):
            Color(uiColor: .systemBackground).opacity(scheme == .light && opacity == 0 ? style.lightFill : style.fill(opacity))
        }
    }
}

extension View {
    func tileSurface(_ tone: TileTone, fill: Double? = nil, reserve: CGFloat = 0) -> some View { modifier(TileSurface(tone: tone, fill: fill, reserve: reserve)) }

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
/// `holding` a press and hold to open the home, which the dashboard's hold to edit then leaves alone.
@MainActor
@Observable
final class ScrollLock {
    var locked = false
    var dimming = false
    var holding = false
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
    @Entry var openTile = EnvironmentAction<String> { _ in }
    @Entry var tileNamespace: Namespace.ID?
    @Entry var scrollLock: ScrollLock?
    @Entry var startEditing = EnvironmentAction<String> { _ in }
    @Entry var tilesEditing = false
}

/// Tap to act. With a level, a short press then a drag up or down sets it. Holding still is left to the dashboard, which
/// starts editing, so `onHold` (the tile's controls) is reached by VoiceOver and by whatever button the tile draws.
struct TileGesture: ViewModifier {
    var onTap: (() -> Void)?
    var onHold: (() -> Void)?
    var level: Double = 0
    @Binding var draft: Double?
    var onLevel: ((Double) -> Void)?

    @State private var from: Double?
    @State private var moved = false
    @State private var height: CGFloat = 1
    @Environment(\.scrollLock) private var lock
    @Environment(\.tilesEditing) private var editing

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = max(1, $0) }
            .onTapGesture { if !editing { onTap?() } }
            .gesture(dim, including: onLevel != nil && !editing ? .all : .subviews)
            .onChange(of: editing) { reset() }
            .haptic(.selection, trigger: draft.map { Int($0 / 25) }, when: { $0 != nil && $1 != nil })
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
            .accessibilityAction { onTap?() }
            .accessibilityAction(named: "Show controls") { onHold?() }
    }

    private var dim: some Gesture {
        LongPressGesture(minimumDuration: 0.25)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                guard !editing, case .second(true, let drag) = value else { return }
                let start = from ?? level
                if from == nil {
                    from = start
                    lock?.locked = true
                }
                guard let drag else { return }
                if !moved {
                    guard abs(drag.translation.height) > 6 else { return }
                    moved = true
                    lock?.dimming = true
                }
                let next = min(100, max(0, (start - drag.translation.height / height * 100).rounded()))
                draft = next
            }
            .onEnded { _ in
                if moved, !editing, let value = draft, let onLevel { onLevel(value) }
                reset()
            }
    }

    private func reset() {
        if from != nil, !editing { lock?.locked = false }
        lock?.dimming = false
        from = nil
        moved = false
    }
}

extension View {
    /// Lets a tile's words wrap onto `lines` only between them: a single word shrinks to fit rather than breaking with a hyphen.
    func wordLines(_ text: String, _ lines: Int) -> some View {
        lineLimit(text.contains(" ") ? lines : 1).minimumScaleFactor(0.7)
    }
}

extension View {
    func tileGesture(onTap: (() -> Void)?, onHold: (() -> Void)?, level: Double = 0, draft: Binding<Double?> = .constant(nil), onLevel: ((Double) -> Void)? = nil) -> some View {
        modifier(TileGesture(onTap: onTap, onHold: onHold, level: level, draft: draft, onLevel: onLevel))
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

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46))
            .foregroundStyle(tone == .rest ? Color.secondary : tone == .on ? tint : tone.primary)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background(Circle().fill(tone == .rest ? Color.primary.opacity(0.08) : tint.opacity(0.18)))
    }
}
