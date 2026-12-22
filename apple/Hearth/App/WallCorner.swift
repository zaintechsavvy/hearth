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
    @AppStorage("page") private var pageId = "home"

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
            if let snapshot = store.snapshot, case let places = Place.all(snapshot, screen: "wall", open: room), places.count > 1,
               let current = room.map(Place.room) ?? (snapshot.pages.first { $0.id == pageId } ?? snapshot.pages.first).map(Place.page) {
                Picker("Place", selection: Binding(get: { current }, set: { go($0) })) {
                    Section { ForEach(places.filter { $0.kind == .page }) { Text($0.name).tag($0) } }
                    Section { ForEach(places.filter { $0.kind == .room }) { Text($0.name).tag($0) } }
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

    private func go(_ place: Place) {
        tab = .home
        withAnimation(Tiles.spring) {
            if place.kind == .page { pageId = place.id }
            room = place.kind == .room ? place.id : nil
        }
    }
}
