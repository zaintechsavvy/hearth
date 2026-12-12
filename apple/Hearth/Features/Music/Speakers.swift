import Foundation

/// A place a player can play, as `speakersFor` in `speakers.ts` lists them.
struct Speaker: Identifiable, Hashable {
    enum Via: Hashable { case current, output, group, move, spotify, wake, voice, unreachable }

    var id: String
    var name: String
    var room: String?
    var via: Via
    var output: String?
    var device: Player?
    var grouped = false
    var reason: String?

    var checked: Bool { via == .current || grouped }
}

enum Speakers {
    private static let services = "^(spotify( connect)?|apple music|amazon( music)?|tunein( radio)?|pandora|deezer|tidal|soundcloud|youtube( music)?|iheart ?radio|napster|qobuz|sirius ?xm|plex|audible|air ?play( ?2)?|chromecast( built-in)?|google cast|alexa|music assistant|internet radio|net ?radio|online music|bbc sounds|radio ?paradise)$"

    static func same(_ a: String, _ b: String) -> Bool { a.trimmingCharacters(in: .whitespaces).lowercased() == b.trimmingCharacters(in: .whitespaces).lowercased() }
    static func isService(_ source: String) -> Bool { source.trimmingCharacters(in: .whitespaces).range(of: services, options: [.regularExpression, .caseInsensitive]) != nil }
    private static func plain(_ name: String) -> String { String(name.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }) }

    static func isSpotify(_ player: Player) -> Bool { player.platform == "spotify" || player.media?.id.lowercased().hasPrefix("spotify:") == true }

    static func outputs(_ player: Player) -> [String] { player.platform == "spotify" ? player.outputs : player.outputs.filter { !isService($0) } }

    /// The speakers worth showing: reachable, not hidden in their source, and not an account such as Spotify itself.
    static func home(_ devices: [Device]) -> [Player] {
        devices.compactMap { if case .mediaPlayer(let player) = $0, player.available, player.auxiliary != true, player.platform != "spotify" { player } else { nil } }
    }

    static func players(_ devices: [Device]) -> [Player] {
        devices.compactMap { if case .mediaPlayer(let player) = $0, player.available, player.auxiliary != true { player } else { nil } }
    }

    /// The names to find among Spotify Connect devices for `player`: its own, or for Spotify's account, where it plays now.
    static func spotifyTargets(_ player: Player) -> [String] {
        player.platform == "spotify" ? [player.output].compactMap(\.self) : [player.name, player.sourceName].compactMap(\.self)
    }

    static func wakeTarget(_ player: Player) -> String? { player.platform == "spotify" ? nil : player.id }

    /// Whether Spotify Connect's `visible` devices include `player`, matched as `matchDevice` does.
    static func spotifySees(_ player: Player, _ visible: [String]) -> Bool {
        let wanted = spotifyTargets(player).map(plain).filter { !$0.isEmpty }
        let names = visible.map(plain)
        return names.contains { wanted.contains($0) } || names.contains { name in wanted.contains { name.contains($0) || $0.contains(name) } }
    }

    static func isCast(_ player: Player, _ wake: SpeakerWake) -> Bool { player.platform == "cast" || wake.cast.contains(player.id) }

    /// How Spotify reaches `player`: it is listed, Hearth wakes it, or someone asks it to play Spotify, as `spotifyVia` decides.
    static func spotifyVia(_ player: Player, _ wake: SpeakerWake?) -> Speaker.Via {
        guard let wake else { return .wake }
        if let visible = wake.visible, spotifySees(player, visible) { return .spotify }
        guard isCast(player, wake), let method = wake.methods[player.integrationId] else { return .wake }
        return method == nil ? .voice : .wake
    }

    /// Whether Spotify's playback is this player's: Spotify's account plays wherever Spotify does; a speaker when it is the one.
    static func playsOn(_ player: Player, _ playback: Playback?) -> Bool {
        guard let playback else { return false }
        if player.platform == "spotify" { return true }
        guard let speaker = playback.speaker else { return false }
        return [player.name, player.sourceName].compactMap(\.self).contains { same($0, speaker) }
    }

    static func isFavourite(_ favourites: [String], _ name: String?) -> Bool {
        guard let name else { return false }
        return favourites.contains { same($0, name) }
    }

    /// Whether to show what `player` plays: everything without favourite speakers, otherwise only what plays on one.
    static func playsOnFavourite(_ player: Player, _ favourites: [String]) -> Bool {
        guard !favourites.isEmpty else { return true }
        let places = player.platform == "spotify" ? [player.output] : [player.name, player.sourceName, player.output]
        return places.contains { isFavourite(favourites, $0) }
    }

    /// Where `player` plays now, for its speaker button.
    static func playingOn(_ player: Player) -> String {
        if player.group.count > 1 { return "\(player.group.count) speakers" }
        if let output = player.output, player.platform == "spotify" || !isService(output) { return output }
        return player.platform == "spotify" ? "Choose a speaker" : player.sourceName ?? player.name
    }

    /// Every speaker in the home, as `player` can reach it, with a speaker its outputs already name listed once.
    static func list(for player: Player, devices: [Device], linked: Bool, spotify: Bool, wake: SpeakerWake?) -> [Speaker] {
        let others = home(devices).filter { $0.id != player.id }
        var claimed = Set<String>()
        let own = outputs(player)
        var list: [Speaker] = own.map { output in
            let match = others.first { same($0.name, output) }
            if let match { claimed.insert(match.id) }
            return Speaker(id: "output:\(output)", name: output, room: match?.room, via: output == player.output ? .current : .output, output: output, device: match)
        }
        if own.isEmpty, player.platform != "spotify" {
            list.append(Speaker(id: "self:\(player.id)", name: player.sourceName ?? player.name, room: player.room, via: .current, device: player))
        }
        for other in others where !claimed.contains(other.id) {
            var speaker = Speaker(id: "device:\(other.id)", name: other.name, room: other.room, via: .move, device: other)
            if player.can.group, other.can.group, other.integrationId == player.integrationId {
                speaker.via = .group
                speaker.grouped = player.group.contains(other.id)
            } else if !other.can.play {
                speaker.via = .unreachable
                speaker.reason = "\(other.name) cannot be sent music from Hearth."
            } else if spotify {
                speaker.via = linked ? spotifyVia(other, wake) : .unreachable
                if !linked { speaker.reason = "Connect Spotify in Hearth's settings on the web and Hearth can start Spotify on \(other.name)." }
            }
            list.append(speaker)
        }
        func rank(_ speaker: Speaker) -> Int { speaker.via == .current ? 0 : speaker.grouped ? 1 : speaker.via == .unreachable ? 3 : 2 }
        return list.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    /// The players in `player`'s group that the home lists, leader first; `player` alone when it plays by itself, as `groupMembers` does.
    static func groupMembers(_ player: Player, devices: [Device]) -> [Player] {
        guard player.group.count > 1 else { return [player] }
        let all = players(devices)
        let members = player.group.compactMap { id in id == player.id ? player : all.first { $0.id == id } }
        return members.isEmpty ? [player] : members
    }

    /// The group's volume: the average of its members that have one, as `groupVolume` does.
    static func groupVolume(_ members: [Player]) -> Double? {
        let levels = members.compactMap(\.volume)
        return levels.isEmpty ? nil : (levels.reduce(0, +) / Double(levels.count)).rounded()
    }

    /// Each member's volume for the group to sit at `target`, keeping their balance, as `groupVolumes` does.
    static func groupVolumes(_ members: [Player], to target: Double) -> [(player: Player, value: Double)] {
        let level = min(100, max(0, target.rounded()))
        let now = groupVolume(members) ?? 0
        return members.compactMap { member in
            guard let current = member.volume, member.can.volume else { return nil }
            let value = now > 0 ? min(100, max(0, (current * level / now).rounded())) : level
            return value == current ? nil : (member, value)
        }
    }
}
