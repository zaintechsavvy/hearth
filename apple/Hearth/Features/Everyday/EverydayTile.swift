import SwiftUI

/// Weather, calendar, reminders, clock, and departures: widgets that read the world rather than a device.
struct EverydayTile: View {
    static let kinds: Set<String> = ["weather", "calendar", "reminders", "clock", "departures"]
    let tile: Tile

    var body: some View {
        PlaceholderTile(tile: tile, device: nil)
    }
}

struct EverydaySheet: View {
    let tile: Tile

    var body: some View {
        EmptyView()
    }
}
