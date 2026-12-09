import SwiftUI

/// A wall tablet hides the tabs, as the web hides its header: the clock and one menu at the top right carry the way around the app and out of wall tablet mode.
struct WallCorner: View {
    @Binding var tab: AppTab
    @Binding var room: String?
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall

    private static let places: [(String, AppTab)] = [("Home", .home), ("Activity", .activity), ("Automations", .automations), ("Settings", .settings)]

    var body: some View {
        HStack(spacing: 12) {
            if tab == .home {
                TimelineView(.everyMinute) { _ in
                    Text(WallClock.now.formatted(date: .omitted, time: .shortened)).font(.title3).monospacedDigit()
                }
                .onBackground()
            }
            Menu {
                Picker("Go to", selection: $tab) {
                    ForEach(Self.places, id: \.0) { Text($0.0).tag($0.1) }
                }
                if let rooms = store.snapshot?.rooms, rooms.count > 1 {
                    Picker("Room", selection: Binding(get: { room }, set: { room = $0; tab = .home })) {
                        Text("Every room").tag(String?.none)
                        ForEach(rooms, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                    .pickerStyle(.menu)
                }
                Section {
                    Button("Rest the screen", systemImage: "moon") { wall.rest() }
                    Button("Leave wall tablet mode", systemImage: "rectangle.portrait.and.arrow.right") { wall.settings.enabled = false }
                }
            } label: {
                Image(systemName: "square.grid.2x2").font(.body).frame(width: 44, height: 44).contentShape(.circle)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("Wall tablet options")
        }
        .padding(.trailing, 20)
        .padding(.top, 6)
    }
}
