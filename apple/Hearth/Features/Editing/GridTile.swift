import SwiftUI

/// One tile in the grid, in and out of editing, so a press and hold that starts editing carries on into dragging it.
/// While editing it wobbles, shows a remove badge, opens its settings on a tap, and drags to a new cell.
struct GridTile<Content: View>: View {
    let tile: Tile
    var editor: DashboardEditor?
    let step: CGSize
    let columns: Int
    let cells: [String: Cell]
    let spans: [String: TileSize]
    var phone = false
    let content: Content
    @Environment(\.scrollLock) private var lock
    @Environment(\.startEditing) private var startEditing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var heldUntil = Date.distantPast
    @State private var yielded = false

    private var dragging: Bool { editor?.dragging == tile.id }
    private var picked: Bool? { editor?.selected.map { $0.contains(tile.id) } }
    private var name: String { tile.label ?? KindInfo.label(tile.kind) }

    var body: some View {
        content
            .allowsHitTesting(editor == nil)
            .modifier(Wobble(active: editor != nil && picked == nil && !dragging && !reduceMotion))
            .scaleEffect(dragging ? 1.03 : 1)
            .shadow(color: .black.opacity(dragging ? 0.28 : 0), radius: 20, y: 10)
            .offset(dragging ? editor?.dragOffset ?? .zero : .zero)
            .animation(Tiles.spring, value: dragging)
            .overlay {
                if picked == true {
                    Tiles.shape.strokeBorder(Color.primary, lineWidth: 2)
                } else if editor?.added == tile.id {
                    Tiles.shape.strokeBorder(Color.primary.opacity(0.5), lineWidth: 2.5).transition(.opacity)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let picked {
                    Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(picked ? Color.primary : Color.secondary)
                        .background(Circle().fill(.background).padding(2))
                        .padding(8)
                        .accessibilityHidden(true)
                } else if let editor, !dragging {
                    Button {
                        Haptics.tap()
                        withAnimation(Tiles.spring) { editor.remove(tile.id, undoable: true) }
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color(uiColor: .systemGray)))
                    }
                    .buttonStyle(.plain)
                    .offset(x: -2, y: -8)
                    .accessibilityLabel("Remove \(name)")
                    .accessibilityIdentifier("remove-\(tile.id)")
                    .transition(.opacity)
                }
            }
            .contentShape(Tiles.shape)
            .gesture(TapGesture().onEnded(tap), including: editor != nil ? .all : .subviews)
            .simultaneousGesture(hold, including: picked == nil ? .all : .subviews)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(tile.id)
            .accessibilityAddTraits(picked == true ? .isSelected : [])
            .accessibilityAction(named: "Customize") { editor?.sheet = .tile(tile.id) }
    }

    private func tap() {
        guard let editor, Date() > heldUntil else { return }
        if picked != nil {
            Haptics.tick()
            editor.toggleSelected(tile.id)
        } else {
            editor.sheet = .tile(tile.id)
        }
    }

    /// Holding still starts editing, and the same touch then moves the tile. A level already being dragged, or a hold to
    /// open the home, keeps the touch until it lifts.
    private var hold: some Gesture {
        LongPressGesture(minimumDuration: 0.5)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return yielded = lock?.holding == true }
                if lock?.holding == true { yielded = true }
                guard !yielded, lock?.dimming != true else { return }
                guard let editor else {
                    lock?.locked = true
                    return startEditing(tile.id)
                }
                if editor.dragging == nil {
                    lock?.locked = true
                    Haptics.tap()
                }
                editor.drag(tile.id, offset: drag?.translation ?? .zero, step: step, cells: cells, spans: spans, columns: columns)
            }
            .onEnded { _ in
                guard !yielded else { return yielded = false }
                guard lock?.dimming != true else { return }
                heldUntil = Date().addingTimeInterval(0.3)
                lock?.locked = false
                withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) { editor?.drop(columns: columns, phone: phone) }
            }
    }
}

/// Compared by what it draws, so the grid redrawing for one tile's change leaves the others alone.
extension GridTile: Equatable where Content: Equatable {
    static func == (a: GridTile, b: GridTile) -> Bool {
        a.tile == b.tile && a.editor === b.editor && a.step == b.step && a.columns == b.columns && a.cells == b.cells && a.spans == b.spans && a.phone == b.phone && a.content == b.content
    }
}

/// A slow, barely perceptible sway of a fraction of a degree, rotation alone, each tile starting at its own point in the
/// swing, at the display's frame rate. The angle is set frame by frame rather than animated, because an animated rotation
/// leaves the tile's glass a frame behind its content; only its size eases, in and out of editing.
private struct Wobble: ViewModifier {
    var active: Bool
    @State private var phase = Double.random(in: 0..<(2 * .pi))
    @State private var amplitude = 0.0

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: !active)) { context in
            content.modifier(Sway(amplitude: amplitude, swing: sin(context.date.timeIntervalSinceReferenceDate * .pi / 0.4 + phase)))
        }
        .onChange(of: active, initial: true) { _, active in withAnimation(.easeInOut(duration: 0.4)) { amplitude = active ? 1 : 0 } }
    }
}

private struct Sway: ViewModifier, Animatable {
    var amplitude: Double
    let swing: Double

    var animatableData: Double {
        get { amplitude }
        set { amplitude = newValue }
    }

    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(0.15 * amplitude * swing))
    }
}
