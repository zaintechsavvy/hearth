import SwiftUI

/// The dashboard's greeting and summary line, set smaller and tighter than other pages' headers so the rooms and tiles sit
/// close below. `trailing` sits level with the greeting, so the header costs no row of its own.
struct HomeHeader<Accessory: View, Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var trailing: Trailing
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 29

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs + 2) {
            HStack(spacing: Space.s) {
                Text(title).font(.system(size: size, weight: .medium)).contentTransition(.interpolate).lineLimit(1).minimumScaleFactor(0.7)
                    .offset(x: -size * 0.04)
                Spacer(minLength: 0)
                trailing
            }
            HStack(spacing: Space.xs) {
                if !subtitle.isEmpty {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary).contentTransition(.numericText()).lineLimit(1).layoutPriority(1)
                }
                accessory
            }
            .offset(x: -1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Space.s)
        .padding(.bottom, Space.xxs)
        .onBackground()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }
}
