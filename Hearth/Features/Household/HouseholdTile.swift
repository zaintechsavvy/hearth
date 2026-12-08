import SwiftUI

/// The household's own lists, kept as widget items: bins, doses, countdowns, notes, Wi-Fi, timers, plants, packages, and appliances.
struct HouseholdTile: View {
    static let kinds: Set<String> = ["bins", "medications", "countdown", "notes", "wifi", "timers", "plants", "packages", "appliances"]
    let tile: Tile

    var body: some View {
        PlaceholderTile(tile: tile, device: nil)
    }
}

struct HouseholdSheet: View {
    let tile: Tile

    var body: some View {
        EmptyView()
    }
}
