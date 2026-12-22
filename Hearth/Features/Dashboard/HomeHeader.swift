import SwiftUI

/// The dashboard's greeting with its controls at the end of the line, then the summary line, set smaller and tighter than
/// other pages' headers so the rooms and tiles sit close below. The controls centre on the greeting's capitals rather than
/// its line box, which runs lower for descenders.
struct HomeHeader<Accessory: View, Bar: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var bar: Bar
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 29

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.s) {
                Text(title).font(.system(size: size, weight: .medium)).contentTransition(.interpolate).lineLimit(1).minimumScaleFactor(0.7)
                    .offset(x: -size * 0.04)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .alignmentGuide(VerticalAlignment.center) { $0[.firstTextBaseline] - UIFont.systemFont(ofSize: size, weight: .medium).capHeight / 2 }
                bar.frame(height: 32)
            }
            .padding(.bottom, Space.xxs)
            HStack(spacing: Space.xs) {
                if !subtitle.isEmpty {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary).contentTransition(.numericText()).lineLimit(1).layoutPriority(1)
                }
                accessory
            }
            .offset(x: -1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Space.xs)
        .padding(.bottom, Space.xxs)
        .onBackground()
        .accessibilityElement(children: .contain)
    }
}
