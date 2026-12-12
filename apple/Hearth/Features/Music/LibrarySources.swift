import Foundation

/// Where the library's music comes from, as `librarySources` in `sources.ts` lists them: the home's Spotify, Music
/// Assistant in Home Assistant read through one of its players, or a Jellyfin server.
struct LibrarySource: Identifiable, Hashable {
    enum Kind: Hashable { case spotify, assistant, jellyfin }

    var id: String
    var name: String
    var kind: Kind
    var integrationId: String?
    var player: String?

    static let spotify = LibrarySource(id: "spotify", name: "Spotify", kind: .spotify)

    var base: String {
        switch kind {
        case .spotify: "/api/spotify"
        case .assistant: "/api/music/assistant/\(APIClient.query(player ?? ""))"
        case .jellyfin: "/api/music/jellyfin/\(APIClient.query(integrationId ?? ""))"
        }
    }

    static func isMusicAssistant(_ player: Player) -> Bool { ["music_assistant", "mass"].contains(player.platform) || player.can.queue }

    private static func players(_ devices: [Device]) -> [Player] { Speakers.players(devices).filter(\.can.play) }

    static func all(_ devices: [Device], integrations: [IntegrationStatus]) -> [LibrarySource] {
        var assistants: [(String, Player)] = []
        for player in players(devices) where isMusicAssistant(player) && !assistants.contains(where: { $0.0 == player.integrationId }) {
            assistants.append((player.integrationId, player))
        }
        let assistant = assistants.map { integration, player in
            let name = assistants.count > 1 ? "Music Assistant, \(integrations.first { $0.id == integration }?.name ?? "Home Assistant")" : "Music Assistant"
            return LibrarySource(id: "assistant:\(integration)", name: name, kind: .assistant, integrationId: integration, player: player.id)
        }
        let jellyfin = integrations.filter { $0.kind == "jellyfin" }.map { LibrarySource(id: "jellyfin:\($0.id)", name: $0.name, kind: .jellyfin, integrationId: $0.id) }
        return [.spotify] + assistant + jellyfin
    }

    /// The speakers the source plays on: Music Assistant's own players, or for Jellyfin any speaker that takes an address.
    func speakers(_ devices: [Device]) -> [Player] {
        let speakers = Self.players(devices).filter { $0.platform != "spotify" }
        switch kind {
        case .spotify: return []
        case .assistant: return speakers.filter { $0.integrationId == integrationId && Self.isMusicAssistant($0) }
        case .jellyfin: return speakers
        }
    }

    /// Where a pick plays from `player`'s library, as `sourceTarget` picks it: the player, its twin by name, one in its room, then the first.
    func target(for player: Player, devices: [Device]) -> Player? {
        let speakers = speakers(devices)
        let names = [player.name, player.sourceName, player.output].compactMap(\.self)
        func named(_ speaker: Player) -> Bool {
            names.contains { name in Speakers.same(name, speaker.name) || speaker.sourceName.map { Speakers.same(name, $0) } == true }
        }
        func roomed(_ speaker: Player) -> Bool {
            guard let room = speaker.room, let own = player.room else { return false }
            return Speakers.same(room, own)
        }
        return speakers.first { $0.id == player.id } ?? speakers.first(where: named) ?? speakers.first(where: roomed) ?? speakers.first
    }
}

struct SourcePlay: Encodable, Sendable {
    var media: MediaRef
    var device: String
    var shuffle: Bool
}

extension APIClient {
    func browse(_ media: MediaRef?, in source: LibrarySource) async throws -> BrowsePage {
        try await get(source.base + "/browse" + (media.map { "?id=\(Self.query($0.id))&type=\(Self.query($0.type))" } ?? ""))
    }

    func search(_ query: String, in source: LibrarySource) async throws -> SearchResult { try await get(source.base + "/search?q=\(Self.query(query))") }

    /// Plays a Jellyfin pick on a speaker; answers how many songs play, which is one where the speaker cannot queue.
    func playJellyfin(_ body: SourcePlay, in source: LibrarySource) async throws -> (playing: Int, total: Int) {
        struct Reply: Decodable { var playing: Int; var total: Int }
        let reply = try JSONDecoder().decode(Reply.self, from: try await post(source.base + "/play", body, timeout: 60))
        return (reply.playing, reply.total)
    }
}
