import SwiftUI

/// Adding, renaming, moving and deleting places, asked for from the Home menu and answered by
/// `placeChanges(_:)`, which shows the sheet, prompt or confirmation and opens what it made.
@MainActor
@Observable
final class PlaceChanges {
    var creating = false
    var renaming: Place?
    var removing: Place?
    var name = ""
    var error: String?

    func rename(_ place: Place) {
        name = place.name
        renaming = place
    }
}

/// The actions of the place shown, in the Home menu.
struct PlaceActions: View {
    let place: Place
    let places: [Place]
    let changes: PlaceChanges
    @Environment(HomeStore.self) private var store

    private var siblings: [Place] { places.filter { $0.kind == place.kind } }

    var body: some View {
        let index = siblings.firstIndex(of: place) ?? 0
        Button("Rename…", systemImage: "pencil") { changes.rename(place) }
        ControlGroup {
            Button("Move Left", systemImage: "arrow.left") { move(by: -1) }.disabled(index == 0)
            Button("Move Right", systemImage: "arrow.right") { move(by: 1) }.disabled(index >= siblings.count - 1)
        }
        if place.kind == .room || siblings.count > 1 {
            Button(place.kind == .page ? "Delete Page…" : "Remove Room…", systemImage: "trash", role: .destructive) { changes.removing = place }
        }
    }

    /// A page moves among the pages; a room past the next room shown, which may skip rooms with no tiles here.
    private func move(by offset: Int) {
        Task {
            do {
                switch place.kind {
                case .page: try await store.change(HomeStore.PageChange.move(place.id, offset))
                case .room:
                    guard let index = siblings.firstIndex(of: place), siblings.indices.contains(index + offset), var order = store.snapshot?.rooms else { return }
                    order.removeAll { $0 == place.id }
                    guard let neighbour = order.firstIndex(of: siblings[index + offset].id) else { return }
                    order.insert(place.id, at: offset > 0 ? neighbour + 1 : neighbour)
                    try await store.change(HomeStore.RoomChange.order(order))
                }
            } catch {
                Haptics.error()
                changes.error = error.localizedDescription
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
            .alert(changes.renaming.map { "Rename \($0.name)" } ?? "", isPresented: Binding(get: { changes.renaming != nil }, set: { if !$0 { changes.renaming = nil } })) {
                TextField(changes.renaming?.kind == .room ? "Kitchen, Office" : "Night, Wall tablet, Kids", text: $changes.name)
                Button("Cancel", role: .cancel) {}
                Button("Save") { if let place = changes.renaming { rename(place) } }
            } message: {
                Text("Up to 30 characters.")
            }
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

    private func rename(_ place: Place) {
        let name = String(changes.name.trimmingCharacters(in: .whitespaces).prefix(30))
        guard !name.isEmpty, name != place.name else { return }
        run {
            switch place.kind {
            case .page: try await store.change(HomeStore.PageChange.rename(place.id, name))
            case .room:
                try await store.change(HomeStore.RoomChange.rename(place.id, name))
                if room.wrappedValue == place.id { room.wrappedValue = name }
            }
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
