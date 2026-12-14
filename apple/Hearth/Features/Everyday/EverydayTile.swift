import SwiftUI

/// Weather, calendar, reminders, clock, and departures: widgets that read the world rather than a device.
struct EverydayTile: View {
    static let kinds: Set<String> = ["weather", "calendar", "reminders", "clock", "departures"]
    let tile: Tile

    var body: some View {
        switch tile.kind {
        case "weather": WeatherTile(tile: tile)
        case "calendar": CalendarTile(tile: tile)
        case "reminders": RemindersTile(tile: tile)
        case "clock": ClockTile(tile: tile)
        default: DeparturesTile(tile: tile)
        }
    }
}

struct EverydaySheet: View {
    let tile: Tile

    var body: some View {
        switch tile.kind {
        case "weather": WeatherSheet(tile: tile)
        case "calendar": CalendarSheet(tile: tile)
        case "reminders": RemindersSheet()
        case "clock": ClockSheet()
        default: DeparturesSheet(tile: tile)
        }
    }
}
