import AppIntents
import SwiftUI

/// What a Live Activity shows on the Lock Screen and in the expanded Dynamic Island. `stale` is ActivityKit's
/// `isStale`: nothing confirmed the state before its stale date, so it is shown as last seen, dimmed.
struct HearthActivityView: View {
    let attributes: HearthActivity
    let state: HearthActivity.ContentState
    var stale = false

    var body: some View {
        HStack(spacing: 14) {
            HearthActivitySymbol(attributes: attributes, state: state).font(.title).frame(width: 44).opacity(stale ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(attributes.name).font(.headline)
                HearthActivityDetail(attributes: attributes, state: state, stale: stale).font(.subheadline).foregroundStyle(.secondary)
            }
            .opacity(stale ? 0.6 : 1)
            Spacer(minLength: 0)
            HearthActivityTrailing(attributes: attributes, state: state)
        }
        .padding(16)
    }
}

struct HearthActivitySymbol: View {
    let attributes: HearthActivity
    let state: HearthActivity.ContentState

    var body: some View {
        Group {
            switch attributes.kind {
            case .garage: Image(systemName: state.state == "Closed" ? "door.garage.closed" : "door.garage.open").foregroundStyle(.orange)
            case .fanTimer: Image(systemName: "fan").foregroundStyle(.teal)
            case .doorbell: Image(systemName: "bell.and.waves.left.and.right").foregroundStyle(.pink)
            case .timer: Image(systemName: "timer").foregroundStyle(.orange)
            }
        }
        .contentTransition(.symbolEffect(.replace))
    }
}

struct HearthActivityDetail: View {
    let attributes: HearthActivity
    let state: HearthActivity.ContentState
    var stale = false

    var body: some View {
        Group {
            switch attributes.kind {
            case .garage where stale: Text("Last seen \(state.state.lowercased()) · \(state.since.formatted(date: .omitted, time: .shortened))")
            case .garage: Text(state.moving ? state.state : "\(state.state) since \(state.since.formatted(date: .omitted, time: .shortened))")
            case .fanTimer: Text(state.endsAt.map { "Until \($0.formatted(date: .omitted, time: .shortened))" } ?? "Stopped")
            case .doorbell: Text("Rang at \(state.since.formatted(date: .omitted, time: .shortened))")
            case .timer: Text(state.endsAt.map { "Rings at \($0.formatted(date: .omitted, time: .shortened))" } ?? state.state)
            }
        }
        .contentTransition(.numericText())
    }
}

/// The countdown, or the garage's Close button.
struct HearthActivityTrailing: View {
    let attributes: HearthActivity
    let state: HearthActivity.ContentState

    var body: some View {
        if let endsAt = state.endsAt, endsAt > state.since {
            Text(timerInterval: state.since...endsAt, countsDown: true)
                .font(.title2.monospacedDigit().weight(.medium))
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110, alignment: .trailing)
        } else if attributes.kind == .garage, !state.moving, state.state != "Closed" {
            Button(intent: CloseGarageActivityIntent(deviceId: attributes.sourceId)) {
                Label("Close", systemImage: "chevron.down").font(.subheadline.weight(.medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .transition(.blurReplace)
        }
    }
}
