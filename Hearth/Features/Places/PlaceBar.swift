import SwiftUI

/// The dashboard's places as one row of glass chips under the greeting: the pages, a thin divider, then the rooms.
/// The row scrolls sideways when they do not fit, keeping the chosen one in view. Chips carry no context menu: one in the
/// dashboard's scroll view makes it hold back every touch on a tile, which loses a quick tap's hint. It is equatable so
/// the dashboard's frequent redraws skip its glass.
struct PlaceBar: View, Equatable {
    let places: [Place]
    let selection: Place?
    let select: (Place) -> Void
    @State private var position: Place?
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 30
    @ScaledMetric(relativeTo: .footnote) private var padding: CGFloat = Space.s

    nonisolated static func == (lhs: PlaceBar, rhs: PlaceBar) -> Bool {
        lhs.places == rhs.places && lhs.places.map(\.name) == rhs.places.map(\.name) && lhs.selection == rhs.selection
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: Space.xs) {
                HStack(spacing: Space.xs) {
                    ForEach(Array(places.enumerated()), id: \.element) { index, place in
                        if index > 0, place.kind == .room, places[index - 1].kind == .page {
                            Capsule().fill(Color.primary.opacity(0.28)).frame(width: 1, height: height * 0.6).padding(.horizontal, Space.xxs).accessibilityHidden(true)
                        }
                        chip(place)
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, Space.xxs)
            }
        }
        .scrollClipDisabled()
        .scrollPosition(id: $position, anchor: .center)
        .onChange(of: selection, initial: true) { _, place in withAnimation(Motion.gentle) { position = place } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Places")
    }

    private func chip(_ place: Place) -> some View {
        let selected = selection == place
        return Button {
            guard !selected else { return }
            Haptics.tick()
            select(place)
        } label: {
            Text(place.name).modifier(Chip(selected: selected, height: height, padding: padding))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(place.identifier)
    }

    private struct Chip: ViewModifier {
        let selected: Bool
        let height: CGFloat
        let padding: CGFloat

        func body(content: Content) -> some View {
            content
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                .padding(.horizontal, padding)
                .frame(height: height)
                .glassEffect(selected ? .regular.tint(Color.primary.opacity(0.88)).interactive() : .regular.tint(Color.primary.opacity(0.04)).interactive(), in: .capsule)
                .contentShape(.capsule)
        }
    }
}
