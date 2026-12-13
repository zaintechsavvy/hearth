import SwiftUI

/// A wall tablet hides the tabs, as the web hides its header: Ask Hearth and one menu at the top right carry the way around
/// the app and out of wall tablet mode. They sit `inset` from the top, or just under the status bar or Dynamic Island where
/// they reach lower, as the web's `max(margin, safe-area-inset-top)`; pages keep `width + gap` clear beside them.
struct WallCorner: View {
    static let size: CGFloat = 44
    static let gap: CGFloat = 12
    static let inset: CGFloat = 20
    static let width: CGFloat = size * 2 + gap

    @Binding var tab: AppTab
    @Binding var room: String?
    var safeTop: CGFloat = 0
    let ask: () -> Void
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall

    private static let places: [(String, AppTab)] = [("Home", .home), ("Activity", .activity), ("Settings", .settings)]

    var body: some View {
        GlassEffectContainer(spacing: Self.gap) {
            HStack(spacing: Self.gap) {
                AskHearthButton(size: Self.size, action: ask)
                menu
            }
        }
        .padding(.top, max(0, Self.inset - safeTop))
        .padding(.trailing, Self.inset)
    }

    private var menu: some View {
        Menu {
            Picker("Go to", selection: $tab) {
                ForEach(Self.places, id: \.0) { Text($0.0).tag($0.1) }
            }
            if let rooms = store.snapshot?.rooms, rooms.count > 1 {
                Picker("Room", selection: Binding(get: { room }, set: { next in tab = .home; withAnimation(Tiles.spring) { room = next } })) {
                    Text("Every room").tag(String?.none)
                    ForEach(rooms, id: \.self) { Text($0).tag(Optional($0)) }
                }
                .pickerStyle(.menu)
            }
            Section {
                Button("Rest the screen", systemImage: "moon") { wall.rest() }
                Button("Leave wall tablet mode", systemImage: "rectangle.portrait.and.arrow.right") { wall.leave() }
            }
        } label: {
            Image(systemName: "square.grid.2x2").font(.body).frame(width: Self.size, height: Self.size).contentShape(.circle)
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Wall tablet options")
    }
}
