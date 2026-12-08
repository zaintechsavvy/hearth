import SwiftUI

/// People, the robot vacuum, the alarm, shopping lists, leak sensors, reading charts, energy, and announcements.
struct GadgetTile: View {
    static let kinds: Set<String> = ["people", "energy", "announce"]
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
        PlaceholderTile(tile: tile, device: device)
    }
}

struct GadgetSheet: View {
    let tile: Tile
    let device: Device?

    var body: some View {
        EmptyView()
    }
}
