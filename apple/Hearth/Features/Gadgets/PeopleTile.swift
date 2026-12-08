import SwiftUI

/// Everyone in the home: who is in, who is out and where, and a phone running low.
struct PeopleTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open

    var body: some View {
        let people = Self.people(store.snapshot)
        Group {
            if people.isEmpty {
                VStack(spacing: 4) {
                    Text("No one to show yet").font(.subheadline.weight(.medium))
                    if tile.size.rows > 1 { Text("Add people in Home Assistant, with the companion app on their phones.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                }
                .padding(14)
            } else if tile.size.rows == 1 {
                HStack(spacing: 12) {
                    HStack(spacing: tile.size.columns >= 4 ? 14 : -8) {
                        ForEach(people.prefix(tile.size.columns >= 4 ? 6 : 4), id: \.base.id) { person in
                            if tile.size.columns >= 4 {
                                HStack(spacing: 8) {
                                    PersonAvatar(person: person, size: 32)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(person.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                        Text(person.whereabouts).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            } else {
                                PersonAvatar(person: person, size: 30)
                            }
                        }
                    }
                    if tile.size.columns < 4 {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Who's home").font(.subheadline.weight(.medium))
                            Text(Self.summary(people)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Who's home").font(.subheadline.weight(.medium))
                        Text(Self.summary(people)).font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(people, id: \.base.id) { PersonRow(person: $0) }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            }
        }
        .tileSurface(.rest)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .accessibilityElement(children: .combine)
    }

    static func people(_ snapshot: HomeSnapshot?) -> [Entity<Person>] {
        (snapshot?.devices ?? []).compactMap { if case .person(let e) = $0 { e } else { nil } }
            .sorted { $0.home != $1.home ? $0.home : $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    static func summary(_ people: [Entity<Person>]) -> String {
        let home = people.filter(\.home).count
        return home == people.count ? "Everyone is home" : home == 0 ? "No one is home" : "\(home) of \(people.count) home"
    }
}

struct PersonRow: View {
    let person: Entity<Person>

    var body: some View {
        HStack(spacing: 10) {
            PersonAvatar(person: person, size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(person.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text([person.whereabouts, person.since.flatMap(ISO8601.parse).map { RelativeTime.string($0) }].compactMap(\.self).joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let battery = person.battery, battery < 20 {
                Image(systemName: "battery.25percent").foregroundStyle(.orange).accessibilityLabel("Phone at \(Int(battery))%")
            }
        }
    }
}

struct PeopleControls: View {
    @Environment(HomeStore.self) private var store

    var body: some View {
        let people = PeopleTile.people(store.snapshot)
        VStack(alignment: .leading, spacing: 16) {
            Text(PeopleTile.summary(people)).font(.title2.weight(.medium))
            VStack(spacing: 14) {
                ForEach(people, id: \.base.id) { person in
                    PersonRow(person: person).padding(14).glassEffect(.regular, in: .rect(cornerRadius: 20))
                }
            }
        }
        .padding(.top, 8)
    }
}
