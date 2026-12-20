import SwiftUI

/// The iPad's places and Ask Hearth as one cluster of Liquid Glass at the bottom corner, where a tab bar along the top would
/// push the home down: the places in a bar that marks the current one as the system tab bar does, and Ask Hearth in a circle
/// as tall as the bar beside it, which melts into the bar while Ask Hearth is open (`ask` is nil).
struct PadTabBar: View {
    @Binding var tab: AppTab
    var ask: (() -> Void)?
    @Namespace private var glass
    @Namespace private var selection

    private static let height: CGFloat = 64
    private static let inset: CGFloat = 4
    private static let icon = Font.system(size: 21, weight: .medium)
    private static let places: [(tab: AppTab, title: String, symbol: String)] = [(.home, "Home", "house"), (.activity, "Activity", "waveform.path.ecg"), (.settings, "Settings", "gearshape")]

    var body: some View {
        GlassEffectContainer(spacing: Space.s) {
            HStack(spacing: Space.xs) {
                HStack(spacing: 0) {
                    ForEach(Self.places, id: \.tab) { place($0) }
                }
                .padding(Self.inset)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("places", in: glass)
                if let ask {
                    Button(action: ask) {
                        Image(systemName: "apple.intelligence")
                            .font(Self.icon)
                            .frame(width: Self.height, height: Self.height)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .glassEffectID("ask", in: glass)
                    .accessibilityLabel("Ask Hearth")
                }
            }
        }
        .animation(Motion.gentle, value: tab)
        .animation(Motion.gentle, value: ask == nil)
    }

    private func place(_ place: (tab: AppTab, title: String, symbol: String)) -> some View {
        let selected = tab == place.tab
        return Button {
            Haptics.tick()
            tab = place.tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: place.symbol).font(Self.icon).symbolVariant(.fill).frame(height: 24)
                Text(place.title).font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
            .frame(width: 62, height: Self.height - Self.inset * 2)
            .background {
                if selected { Capsule().fill(Color.primary.opacity(0.12)).matchedGeometryEffect(id: "selection", in: selection) }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(place.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
