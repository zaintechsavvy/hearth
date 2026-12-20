import Foundation

/// The tile each Activity line is about, so the line reads under the name and icon that tile shows, whatever the server
/// called the device. A line names its device by the server's id: a tile's own device, the Home Assistant twin of an
/// Apple Home tile (picked on the tile, or found by the server), or, for a change this app reported from Apple Home, the
/// key the server files those under, made from the names in the tile's link.
@MainActor
struct ActivityTiles {
    private let snapshot: HomeSnapshot?
    private let homeKit: (any HomeKitDeviceSource)?
    private var tiles: [String: SavedTile] = [:]

    init(_ snapshot: HomeSnapshot?, homeKit: (any HomeKitDeviceSource)?) {
        self.snapshot = snapshot
        self.homeKit = homeKit
        for tile in snapshot?.pages.flatMap(\.layout) ?? [] where tile.kind != nil {
            guard let link = tile.link, !["camera:", "scene:", "slot:"].contains(where: link.hasPrefix) else { continue }
            let picked = tile.options?.text("twin")
            let twin = picked == nil ? snapshot?.twins?[tile.id] : picked.flatMap { $0.isEmpty ? nil : $0 }
            for id in [link, twin, Self.appleKey(link, homeKit: homeKit)].compactMap(\.self) {
                if let kept = tiles[id], kept.label != nil || tile.label == nil { continue }
                tiles[id] = tile
            }
        }
    }

    /// The key the server files the app's reports of an Apple Home device under: the names its link carries.
    static func appleKey(_ link: String, homeKit: (any HomeKitDeviceSource)?) -> String? {
        guard HomeKitDevices.id(link) != nil else { return nil }
        let fields = HomeKitDevices.fields(link.contains("?") ? link : homeKit?.link(link) ?? link)
        guard fields["name"] != nil else { return nil }
        return "homekit:" + ["name", "service", "type", "room"].map { fields[$0]?.lowercased() ?? "" }.joined(separator: "|")
    }

    func tile(_ id: String?) -> SavedTile? { id.flatMap { tiles[$0] } }

    /// The line's tile is kept out of Activity, which the server applies once the tile is saved; until then, here.
    func hidden(_ entry: ActivityEntry) -> Bool {
        (entry.deviceIds ?? entry.deviceId.map { [$0] } ?? []).contains { tile($0)?.options?.flag("quiet") == true }
    }

    /// The tile's id for the device a line is about, else the line's own key for it, so two ids for one device compare equal.
    func identity(_ id: String?) -> String? {
        guard let id else { return nil }
        return tile(id)?.id ?? Self.appleKey(id, homeKit: homeKit) ?? id
    }

    /// The name the device's tile shows: its label, else its device's name.
    func name(_ id: String?) -> String? {
        guard let tile = tile(id) else { return nil }
        if let label = tile.label?.trimmingCharacters(in: .whitespaces), !label.isEmpty { return label }
        return snapshot?.device(tile.link)?.name ?? HomeKitDevices.name(tile.link)
    }

    /// The line under its tile's name and room, a line of several devices under each one's name, and each line it stands
    /// for under theirs.
    func named(_ entry: ActivityEntry) -> ActivityEntry {
        var entry = entry
        if let ids = entry.deviceIds, ids.count > 1 {
            let names = ids.compactMap { name($0) ?? snapshot?.device($0)?.name }
            if names.count == ids.count {
                entry.name = Self.list(names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
                let renamed = Dictionary(ids.compactMap { id in snapshot?.device(id).flatMap { device in name(id).map { (device.name, $0) } } }, uniquingKeysWith: { first, _ in first })
                entry.members = entry.members?.map { ActivityMember(name: renamed[$0.name] ?? $0.name, at: $0.at) }
            }
        } else if let tile = tile(entry.deviceId) {
            entry.name = name(entry.deviceId) ?? entry.name
            entry.room = snapshot?.device(tile.link)?.room ?? entry.room
        }
        entry.group = entry.group?.map(named)
        return entry
    }

    /// The icon picked on the line's tile, when one was.
    func icon(_ entry: ActivityEntry) -> String? {
        guard (entry.deviceIds?.count ?? 1) == 1 else { return nil }
        return tile(entry.deviceId)?.icon ?? entry.icon
    }

    /// The device whose kind gives a line its icon when none was picked: its tile's device, else its own.
    /// An Apple Home device on no tile is found by the key the server writes its changes under.
    func device(_ entry: ActivityEntry) -> Device? {
        if let device = snapshot?.device(tile(entry.deviceId)?.link) ?? snapshot?.device(entry.deviceId) { return device }
        guard let key = entry.deviceId, key.hasPrefix("homekit:"), key.contains("|") else { return nil }
        return snapshot?.devices.first { $0.isHomeKit && Self.appleKey($0.id, homeKit: homeKit) == key }
    }

    private static func list(_ names: [String]) -> String {
        names.count <= 2 ? names.joined(separator: " and ") : names.dropLast().joined(separator: ", ") + ", and " + names[names.count - 1]
    }
}

extension HomeStore {
    /// `entries` with the lines for changes sent from here that none of them tells of yet, by `by`, newest first, leaving
    /// out tiles kept out of Activity.
    func withSent(_ entries: [ActivityEntry], tiles: ActivityTiles, by: String?) -> [ActivityEntry] {
        let told = entries.flatMap { [$0] + ($0.group ?? []) }
        let pending = sentLines.filter { sent in
            let device = tiles.identity(sent.deviceId)
            return !tiles.hidden(sent) && !told.contains { line in
                line.what == sent.what && line.date > sent.date.addingTimeInterval(-15)
                    && (line.deviceIds ?? line.deviceId.map { [$0] } ?? []).contains { tiles.identity($0) == device }
            }
        }
        let entries = entries.filter { !tiles.hidden($0) }
        guard !pending.isEmpty else { return entries }
        return (pending.map { line in
            var line = line
            line.by = by
            return line
        } + entries).sorted { $0.date > $1.date }
    }
}
