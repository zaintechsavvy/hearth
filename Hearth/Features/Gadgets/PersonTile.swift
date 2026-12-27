import SwiftUI

/// One person: home or where they are, and since when.
struct PersonTile: View {
    let tile: Tile
    let person: Entity<Person>
    @Environment(\.openTile) private var open

    private var name: String { tile.label ?? person.name }
    private var since: String? { person.since.flatMap(ISO8601.parse).map { RelativeTime.string($0) } }

    var body: some View {
        Group {
            if tile.size == TileSize(1, 1) {
                VStack(spacing: 6) {
                    PersonAvatar(person: person, size: 40)
                    Text(name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(person.whereabouts).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).tileValue()
                }
                .padding(8)
            } else {
                HStack(spacing: 12) {
                    PersonAvatar(person: person, size: 38)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        Text([person.whereabouts, since].compactMap(\.self).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8).tileValue()
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
            }
        }
        .tileSurface(.rest)
        .opacity(person.available ? 1 : 0.55)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(person.whereabouts)")
    }
}

struct PersonControls: View {
    let person: Entity<Person>

    var body: some View {
        VStack(spacing: 14) {
            PersonAvatar(person: person, size: 120).padding(.top, 12)
            Text(person.whereabouts).font(.largeTitle.weight(.medium))
            if let since = person.since.flatMap(ISO8601.parse) {
                Text("\(person.home ? "Arrived" : "Left") \(RelativeTime.string(since))").font(.subheadline).foregroundStyle(.secondary)
            }
            if let battery = person.battery {
                Label("Phone at \(Int(battery))%", systemImage: battery < 20 ? "battery.25percent" : "battery.75percent")
                    .font(.subheadline)
                    .foregroundStyle(battery < 20 ? Color.orange : .secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
