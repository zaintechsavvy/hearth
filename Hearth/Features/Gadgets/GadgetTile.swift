import SwiftUI

/// People, the robot vacuum, the alarm, shopping lists, leak sensors, reading charts, energy, device health, and announcements.
struct GadgetTile: View {
    static let kinds: Set<String> = ["people", "energy", "announce", "health"]
    let tile: Tile
    let device: Device?

    static func handles(_ tile: Tile, _ device: Device?) -> Bool {
        switch device {
        case .person?, .vacuum?, .alarm?, .todo?: true
        case .binarySensor(let e)? where e.sensorClass == "leak" || tile.kind == "leak": true
        case .sensor? where tile.size.rows >= 2: true
        default: kinds.contains(tile.kind)
        }
    }

    var body: some View {
        switch device {
        case .person(let e)?: PersonTile(tile: tile, person: e)
        case .vacuum(let e)?: VacuumTile(tile: tile, vacuum: e)
        case .alarm(let e)?: AlarmTile(tile: tile, alarm: e)
        case .todo(let e)?: TodoTile(tile: tile, list: e)
        case .binarySensor(let e)?: LeakTile(tile: tile, sensor: e)
        case .sensor(let e)?: ChartTile(tile: tile, sensor: e)
        default:
            switch tile.kind {
            case "people": PeopleTile(tile: tile)
            case "energy": EnergyTile(tile: tile)
            case "health": HealthTile(tile: tile)
            default: AnnounceTile(tile: tile)
            }
        }
    }
}

struct GadgetSheet: View {
    let tile: Tile
    let device: Device?

    var body: some View {
        switch device {
        case .person(let e)?: PersonControls(person: e)
        case .vacuum(let e)?: VacuumControls(vacuum: e)
        case .alarm(let e)?: AlarmControls(alarm: e)
        case .todo(let e)?: TodoList(list: e, title: tile.label ?? e.name, header: false).padding(.top, 8)
        case .binarySensor(let e)?: LeakControls(sensor: e)
        case .sensor(let e)?: ChartControls(sensor: e, tint: .tile(tile.color ?? "teal"))
        default:
            switch tile.kind {
            case "people": PeopleControls()
            case "energy": EnergyControls(tile: tile)
            case "health": HealthControls()
            default: AnnounceForm(tile: tile).padding(.top, 8)
            }
        }
    }
}
