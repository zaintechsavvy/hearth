import SwiftUI

/// The iPad's places in a glass pill at the bottom corner beside Ask Hearth, where a tab bar along the top would push the
/// home down.
struct PadTabBar: View {
    @Binding var tab: AppTab
    @Namespace private var selection

    private static let places: [(tab: AppTab, title: String, symbol: String)] = [(.home, "Home", "house"), (.activity, "Activity", "waveform.path.ecg"), (.settings, "Settings", "gearshape")]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Self.places, id: \.tab) { place in
                Button {
                    Haptics.tick()
                    tab = place.tab
                } label: {
                    Image(systemName: place.symbol)
                        .font(.title3)
                        .foregroundStyle(.primary.opacity(tab == place.tab ? 1 : 0.8))
                        .frame(width: 56, height: 48)
                        .background {
                            if tab == place.tab { Capsule().fill(.white.opacity(0.16)).matchedGeometryEffect(id: "place", in: selection) }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(place.title)
                .accessibilityAddTraits(tab == place.tab ? .isSelected : [])
            }
        }
        .padding(4)
        .glassEffect(.regular.interactive(), in: .capsule)
        .animation(Motion.gentle, value: tab)
    }
}
