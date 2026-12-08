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
        case .lit(let tint): Color.litInk.mix(with: tint, by: 0.25)
        }
    }

    var secondary: Color {
        switch self {
        case .rest: Color.secondary
        case .on: Color.onInk.opacity(0.6)
        case .lit(let tint): Color.litInk.mix(with: tint, by: 0.2).opacity(0.78)
        }
    }

    static func litGradient(_ tint: Color) -> LinearGradient {
        LinearGradient(colors: [Color(hex: "#fdf6e0").mix(with: tint, by: 0.58), Color(hex: "#ecdcb4").mix(with: tint, by: 0.8)], startPoint: .top, endPoint: .bottom)
    }
}

enum Tiles {
    static let radius: CGFloat = 26
    static let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)
}

/// The glass every tile wears, with what lights it drawn on the glass beneath the content.
struct TileSurface: ViewModifier {
    var tone: TileTone
    /// A small dimmable light fills from the bottom to its brightness instead of lighting whole.
    var fill: Double?
    @Environment(\.colorScheme) private var scheme
    @AppStorage(TileStyle.key) private var style = TileStyle.frosted
    @AppStorage(TileStyle.opacityKey) private var opacity = 0.0

    func body(content: Content) -> some View {
        content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background { surface.animation(Tiles.spring, value: fill).animation(Tiles.spring, value: tone) }
            .clipShape(Tiles.shape)
            .glassEffect(style == .clear ? .clear.interactive() : .regular.interactive(), in: Tiles.shape)
            .contentShape(Tiles.shape)
    }

    @ViewBuilder private var surface: some View {
        switch (tone, fill) {
        case (.lit(let tint), let fill?):
            GeometryReader { proxy in
                TileTone.litGradient(tint)
                    .frame(height: proxy.size.height * fill)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        case (.lit(let tint), nil):
            TileTone.litGradient(tint)
        case (.on, _):
            LinearGradient(colors: scheme == .dark ? [Color(white: 0.95), Color(white: 0.85)] : [Color.white.opacity(0.97), Color(white: 0.96).opacity(0.94)], startPoint: .top, endPoint: .bottom)
        case (.rest, _):
            Color(uiColor: .systemBackground).opacity(style.fill(opacity))
        }
    }
}

extension View {
    func tileSurface(_ tone: TileTone, fill: Double? = nil) -> some View { modifier(TileSurface(tone: tone, fill: fill)) }
}

/// Set while a finger drags a level, so the dashboard holds still under it.
@MainActor
@Observable
final class ScrollLock {
    var locked = false
}

/// A closure in the environment that compares equal to any other, so setting it never re-renders the views that read it.
struct EnvironmentAction<Input>: Equatable {
    let perform: @MainActor (Input) -> Void

    init(_ perform: @escaping @MainActor (Input) -> Void) { self.perform = perform }

    @MainActor func callAsFunction(_ input: Input) { perform(input) }

    static func == (_: Self, _: Self) -> Bool { true }
}

extension EnvironmentValues {
    @Entry var openTile = EnvironmentAction<String> { _ in }
    @Entry var confirmCommand = EnvironmentAction<(Device, DeviceCommand)> { _ in }
    @Entry var tileNamespace: Namespace.ID?
    @Entry var scrollLock: ScrollLock?
}

/// Tap to act, press and hold for more. With a level, holding readies a drag up or down that sets it; letting go
/// without dragging opens the tile instead.
struct TileGesture: ViewModifier {
    var onTap: (() -> Void)?
    var onHold: (() -> Void)?
    var level: Double = 0
    @Binding var draft: Double?
    var onLevel: ((Double) -> Void)?

    @GestureState private var pressing = false
    @State private var from: Double?
    @State private var moved = false
    @State private var height: CGFloat = 1
    @Environment(\.scrollLock) private var lock

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressing || from != nil ? 0.97 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: pressing || from != nil)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = max(1, $0) }
            .onTapGesture { onTap?() }
            .gesture(hold, including: onHold != nil || onLevel != nil ? .all : .subviews)
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
            .accessibilityAction { onTap?() }
            .accessibilityAction(named: "Show controls") { onHold?() }
    }

    private var hold: some Gesture {
        LongPressGesture(minimumDuration: 0.35)
            .updating($pressing) { value, state, _ in state = value }
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if from == nil {
                    from = level
                    Haptics.press()
                    if onLevel != nil { lock?.locked = true }
                }
                guard let drag, onLevel != nil, let start = from else { return }
                if abs(drag.translation.height) > 6 { moved = true }
                guard moved else { return }
                let next = min(100, max(0, (start - drag.translation.height / height * 100).rounded()))
                if Int(next / 10) != Int((draft ?? start) / 10) { Haptics.tick() }
                draft = next
            }
            .onEnded { _ in
                lock?.locked = false
                if moved, let value = draft, let onLevel { onLevel(value) } else { onHold?() }
                from = nil
                moved = false
            }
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

/// The round badge behind a card's icon.
struct TileBadge: View {
    var symbol: String
    var tone: TileTone
    var tint: Color
    var size: CGFloat = 40
    var spin = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .symbolVariant(tone == .rest ? .none : .fill)
            .foregroundStyle(tone == .rest ? Color.secondary : tone == .on ? tint : tone.primary)
            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: spin)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background(Circle().fill(tone == .rest ? Color.primary.opacity(0.08) : tint.opacity(0.18)))
    }
}
