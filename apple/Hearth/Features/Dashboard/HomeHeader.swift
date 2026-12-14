import SwiftUI

/// The dashboard's greeting and summary line, set smaller and tighter than other pages' headers so the rooms and tiles sit close below.
struct HomeHeader<Accessory: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: Accessory
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 29

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: size, weight: .medium)).contentTransition(.interpolate).lineLimit(1).minimumScaleFactor(0.7)
                .offset(x: -size * 0.04)
            HStack(spacing: Space.xs) {
                if !subtitle.isEmpty {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary).contentTransition(.numericText()).lineLimit(1).layoutPriority(1)
                }
                accessory
            }
            .offset(x: -1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, -Space.xxs)
        .onBackground()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }
}
