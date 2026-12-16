#if DEBUG
import SwiftUI

/// Each Live Activity's Lock Screen presentation, for screenshots: launch with `-gallery activity`.
struct ActivityGallery: View {
    private let now = Date()

    var body: some View {
        VStack(spacing: 14) {
            Text(now.formatted(date: .omitted, time: .shortened)).font(.system(size: 88, weight: .semibold)).foregroundStyle(.white).padding(.top, 70)
            card(.garage, "demo:garage", "Garage door", .init(state: "Opening", since: now, moving: true))
            card(.garage, "demo:garage", "Garage door", .init(state: "Open", since: now.addingTimeInterval(-20 * 60)), stale: true)
            card(.fanTimer, "demo:thermostat", "Living room fan", .init(state: "Running", since: now, endsAt: now.addingTimeInterval(25 * 60)))
            card(.doorbell, "demo:doorbell", "Front door", .init(state: "Rang", since: now))
            card(.timer, "pasta", "Pasta", .init(state: "Running", since: now, endsAt: now.addingTimeInterval(9 * 60)))
            Spacer()
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(hex: "#3a4a6b"), Color(hex: "#a8735a")], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func card(_ kind: HearthActivity.Kind, _ id: String, _ name: String, _ state: HearthActivity.ContentState, stale: Bool = false) -> some View {
        HearthActivityView(attributes: HearthActivity(kind: kind, sourceId: id, name: name), state: state, stale: stale)
            .background(Color(hex: "#1f1c1a").opacity(0.85), in: .rect(cornerRadius: 24, style: .continuous))
            .environment(\.colorScheme, .dark)
    }
}
#endif
