import SwiftUI

/// The dashboard's greeting on a wall tablet, as the web sets it: the greeting and the time on one row, level with the corner
/// menu and stopping short of it, and the date and summary under them.
struct WallHeader<Accessory: View>: View {
    let title: String
    let subtitle: String
    /// How far the page already starts below the top of the screen, so the row lands level with the corner menu.
    var safeTop: CGFloat = 0
    @ViewBuilder var accessory: Accessory
    @ScaledMetric(relativeTo: .title2) private var size = 25.0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 16) {
                Text(title).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.interpolate)
                Spacer(minLength: 0)
                TimelineView(.everyMinute) { _ in
                    Text(WallClock.now.formatted(date: .omitted, time: .shortened)).monospacedDigit().contentTransition(.numericText())
                }
                .fixedSize()
            }
            .font(.system(size: size, weight: .medium))
            .frame(minHeight: WallCorner.size)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    lede.fixedSize()
                    accessory
                }
                VStack(alignment: .leading, spacing: 8) {
                    lede
                    accessory
                }
            }
        }
        .padding(.trailing, WallCorner.width + WallCorner.gap)
        .padding(.top, max(0, WallCorner.inset - safeTop))
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onBackground()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("wallHeader")
    }

    private var lede: some View {
        Text(subtitle).font(.subheadline).foregroundStyle(.secondary).contentTransition(.numericText())
    }
}
