import SwiftUI

/// Adding and deleting places, asked for from the Home menu and answered by `placeChanges(_:)`, which shows the sheet
/// or confirmation and opens what it made.
@MainActor
@Observable
final class PlaceChanges {
    var creating = false
    var removing: Place?
    var error: String?
}

/// The place shown's section of the Home menu, left out for the only page. Rooms are renamed and reordered in Settings.
struct PlaceActions: View {
    let place: Place
    let pages: Int
    let changes: PlaceChanges

    var body: some View {
        if place.kind == .room || pages > 1 {
            Section(place.name) {
                Button(place.kind == .page ? "Delete Page…" : "Remove Room…", systemImage: "trash", role: .destructive) { changes.removing = place }
            }
        }
    }
}

extension View {
    func placeChanges(_ changes: PlaceChanges) -> some View { modifier(PlaceChangesPresenter(changes: changes)) }
}

private struct PlaceChangesPresenter: ViewModifier {
    @Bindable var changes: PlaceChanges
    @Environment(HomeStore.self) private var store
    @Environment(\.homeRoom) private var room
    @AppStorage("page") private var pageId = "home"

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $changes.creating) { NewPlaceSheet(add: add) }
            .confirmationDialog(changes.removing.map { "\($0.kind == .page ? "Delete" : "Remove") \($0.name)?" } ?? "",
                                isPresented: Binding(get: { changes.removing != nil }, set: { if !$0 { changes.removing = nil } }), titleVisibility: .visible, presenting: changes.removing) { place in
                Button(place.kind == .page ? "Delete Page" : "Remove Room", role: .destructive) { remove(place) }
            } message: { place in
                Text(place.kind == .page ? "Its tiles go with it." : "Its devices move to no room. Their tiles stay on their pages.")
            }
            .alert("Could not change your places", isPresented: Binding(get: { changes.error != nil }, set: { if !$0 { changes.error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(changes.error ?? "")
            }
    }

    private func add(_ kind: Place.Kind, _ name: String) async throws {
        switch kind {
        case .page:
            guard let id = try await store.change(HomeStore.PageChange.add(name)) else { return }
            withAnimation(Tiles.spring) { pageId = id }
        case .room:
            try await store.change(HomeStore.RoomChange.add(name))
            withAnimation(Tiles.spring) { room.wrappedValue = name }
        }
    }

    private func remove(_ place: Place) {
        run {
            switch place.kind {
            case .page:
                if pageId == place.id || !(store.snapshot?.pages.contains { $0.id == pageId } ?? true), let next = store.snapshot?.pages.first(where: { $0.id != place.id }) {
                    withAnimation(Tiles.spring) { pageId = next.id }
                }
                try await store.change(HomeStore.PageChange.remove(place.id))
            case .room:
                if room.wrappedValue == place.id { withAnimation(Tiles.spring) { room.wrappedValue = nil } }
                try await store.change(HomeStore.RoomChange.remove(place.id))
            }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch {
                Haptics.error()
                changes.error = error.localizedDescription
            }
        }
    }
}
