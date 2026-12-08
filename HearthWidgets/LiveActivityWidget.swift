import ActivityKit
import SwiftUI
import WidgetKit

struct HearthLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: HearthActivity.self) { context in
            HearthActivityView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Color(hex: "#1f1c1a").opacity(0.85))
                .activitySystemActionForegroundColor(.white)
                .environment(\.colorScheme, .dark)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HearthActivitySymbol(attributes: context.attributes, state: context.state).font(.title2).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.attributes.name).font(.headline)
                        HearthActivityDetail(attributes: context.attributes, state: context.state).font(.caption).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HearthActivityTrailing(attributes: context.attributes, state: context.state).padding(.trailing, 6)
                }
            } compactLeading: {
                HearthActivitySymbol(attributes: context.attributes, state: context.state)
            } compactTrailing: {
                if let endsAt = context.state.endsAt, endsAt > context.state.since {
                    Text(timerInterval: context.state.since...endsAt, countsDown: true).monospacedDigit().frame(maxWidth: 52)
                } else {
                    Text(context.state.state).font(.caption)
                }
            } minimal: {
                HearthActivitySymbol(attributes: context.attributes, state: context.state)
            }
            .keylineTint(.orange)
        }
        .supplementalActivityFamilies([.small])
    }
}
