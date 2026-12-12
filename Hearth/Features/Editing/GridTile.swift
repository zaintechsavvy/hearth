import SwiftUI

/// One tile in the grid, in and out of editing, so a press and hold that starts editing carries on into dragging it.
/// While editing it wobbles, opens its settings on a tap, and drags to a new cell.
struct GridTile<Content: View>: View {
    let tile: Tile
    var editor: DashboardEditor?
    let step: CGSize
    let columns: Int
    let cells: [String: Cell]
    let spans: [String: TileSize]
    var phone = false
    /// A tablet's pages while editing, which a drag can carry the tile across.
    var paging: PageFrame?
    let content: Content
    @Environment(\.scrollLock) private var lock
    @Environment(\.startEditing) private var startEditing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var heldUntil = Date.distantPast
    @State private var yielded = false

    private var dragging: Bool { editor?.dragging == tile.id }
    private var picked: Bool? { editor?.selected.map { $0.contains(tile.id) } }

    var body: some View {
        content
            .allowsHitTesting(editor == nil)
            .modifier(Wobble(active: editor != nil && picked == nil && !dragging && !reduceMotion))
            .background { if dragging { LiftShadow().transition(.opacity) } }
            .scaleEffect(dragging ? 1.03 : 1)
            .haptic(.impact(weight: .light), trigger: dragging)
            .offset(dragging ? editor?.dragOffset ?? .zero : .zero)
            .animation(Tiles.spring, value: dragging)
            .overlay {
                if picked == true {
                    Tiles.shape.strokeBorder(Color.primary, lineWidth: 2)
                } else if editor?.added == tile.id {
                    Tiles.shape.strokeBorder(Color.primary.opacity(0.5), lineWidth: 2.5).transition(.opacity)
                }
            }
            .contentShape(Tiles.shape)
            .gesture(TapGesture().onEnded(tap), including: editor != nil ? .all : .subviews)
            .gesture(HoldThenDrag(duration: 0.5, enabled: picked == nil, changed: held, ended: released))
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
    private func held(_ value: HoldThenDrag.Value) {
        if lock?.holding == true { yielded = true }
        guard !yielded, lock?.dimming != true else { return }
        guard let editor else {
            lock?.locked = true
            return startEditing(tile.id)
        }
        if editor.dragging == nil { lock?.locked = true }
        editor.drag(tile.id, offset: value.translation, at: value.global.x, step: step, cells: cells, spans: spans, columns: columns, paging: paging)
    }

    private func released() {
        guard !yielded else { return yielded = false }
        guard lock?.dimming != true else { return }
        heldUntil = Date().addingTimeInterval(0.3)
        lock?.locked = false
        withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) { editor?.drop(columns: columns, phone: phone) }
    }
}

/// A tile's remove badge, or its selection mark, at its top trailing corner. The grid draws these above its glass
/// container, which draws every tile's glass over anything outside the glass's own content.
struct TileCorner: View {
    let tile: Tile
    let editor: DashboardEditor

    private var picked: Bool? { editor.selected.map { $0.contains(tile.id) } }

    var body: some View {
        Group {
            if let picked {
                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(picked ? Color.primary : Color.secondary)
                    .background(Circle().fill(.background).padding(2))
                    .padding(8)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else if editor.dragging != tile.id {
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
                .accessibilityLabel("Remove \(tile.label ?? KindInfo.label(tile.kind))")
                .accessibilityIdentifier("remove-\(tile.id)")
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}

/// The shadow under a lifted tile, cut away inside the tile so its glass shows only what is behind it. It is drawn only
/// while a tile is lifted, as a shadow on every tile costs an offscreen pass each frame the page scrolls.
private struct LiftShadow: View {
    var body: some View {
        Tiles.shape.fill(.black)
            .shadow(color: .black.opacity(0.28), radius: 20, y: 10)
            .mask {
                Rectangle().padding(-60).overlay(Tiles.shape.blendMode(.destinationOut)).compositingGroup()
            }
            .allowsHitTesting(false)
    }
}

/// Compared by what it draws, so the grid redrawing for one tile's change leaves the others alone.
extension GridTile: Equatable where Content: Equatable {
    static func == (a: GridTile, b: GridTile) -> Bool {
        a.tile == b.tile && a.editor === b.editor && a.step == b.step && a.columns == b.columns && a.cells == b.cells && a.spans == b.spans && a.phone == b.phone && a.paging == b.paging && a.content == b.content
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
