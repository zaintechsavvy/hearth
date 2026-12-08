import SwiftUI

/// A tile while the dashboard is edited: it draws a little smaller so the remove button on its corner covers nothing,
/// wobbles, drags to a new cell after a short hold, opens its settings on a
/// tap, and has a button to take it off the page.
struct EditableTile<Content: View>: View {
    let tile: Tile
    let editor: DashboardEditor
    let step: CGSize
    let columns: Int
    var movable = true
    @ViewBuilder var content: () -> Content
    @Environment(\.scrollLock) private var lock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wobble = false

    private var dragging: Bool { editor.dragging == tile.id }

    var body: some View {
        content()
            .allowsHitTesting(false)
            .rotationEffect(.degrees(reduceMotion || dragging ? 0 : wobble ? 0.6 : -0.6))
            .scaleEffect(dragging ? 1.04 : 0.92)
            .shadow(color: .black.opacity(dragging ? 0.25 : 0), radius: 18, y: 12)
            .offset(dragging ? editor.dragOffset : .zero)
            .contentShape(Tiles.shape)
            .onTapGesture { editor.sheet = .tile(tile.id) }
            .gesture(move, including: movable ? .all : .subviews)
            .overlay(alignment: .topLeading) {
                if !dragging {
                    Button {
                        Haptics.tap()
                        withAnimation(Tiles.spring) { editor.remove(tile.id) }
                    } label: {
                        Image(systemName: "minus").font(.system(size: 13, weight: .bold)).frame(width: 28, height: 28)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .offset(x: -13, y: -13)
                    .accessibilityLabel("Remove \(tile.label ?? tile.kind)")
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.16 + Double(abs(tile.id.hashValue % 5)) * 0.01).repeatForever(autoreverses: true)) { wobble = true }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Customize") { editor.sheet = .tile(tile.id) }
    }

    private var move: some Gesture {
        LongPressGesture(minimumDuration: 0.2)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if editor.dragging == nil {
                    Haptics.press()
                    lock?.locked = true
                }
                editor.drag(tile.id, offset: drag?.translation ?? .zero, step: step, columns: columns)
            }
            .onEnded { _ in
                lock?.locked = false
                withAnimation(Tiles.spring) { editor.drop(columns: columns) }
            }
    }
}
