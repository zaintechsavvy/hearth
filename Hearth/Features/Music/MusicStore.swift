import Foundation
import Observation

/// The home's music beside its devices: Spotify's own playback, read straight from Spotify so a skip shows at once, the
/// starred speakers, the library, and the queue. Commands go through Spotify while it plays on a player and through the
/// player's integration otherwise, as `use-live-player.ts` does. The demo plays its own library through `DemoHome`.
@MainActor
@Observable
final class MusicStore {
    private struct Sent {
        var command: MediaCommand
        var at: Date
        var settleAfter: Date
        var upcoming: QueuedTrack?
        var from: String?
    }

    private static let settle: TimeInterval = 0.4
    private static let giveUp: TimeInterval = 6

    let home: HomeStore
    private(set) var linked = false
    private(set) var favourites: [String] = [] { didSet { AppGroup.favouriteSpeakers = favourites } }
    private(set) var playback: Playback?
    private(set) var readAt = Date.distantPast
    private(set) var queue: [QueuedTrack]?
    private(set) var recent: RecentPlays?
    private(set) var recentFailed = false
    /// Full players open now, which read Spotify faster.
    var watching = 0
    private var sent: [String: Sent] = [:]

    init(home: HomeStore) {
        self.home = home
        if home.isDemo { linked = true }
    }

    private var client: APIClient? { if case .server(let client) = home.backend { client } else { nil } }

    // MARK: Reading

    /// Runs while the app is open: Spotify's playback every second and a half with a player open, every five otherwise.
    func run() async {
        await loadStatus()
        var tick = 0
        while !Task.isCancelled {
            if home.isDemo {
                advanceDemo()
            } else if linked, !Speakers.players(home.snapshot?.devices ?? []).isEmpty {
                await read()
                if watching > 0, tick % 4 == 0 { await loadQueue() }
            }
            if tick % 120 == 119 { await loadStatus() }
            tick += 1
            try? await Task.sleep(for: .seconds(home.isDemo ? 1 : watching > 0 ? 1.5 : 5))
        }
    }

    func loadStatus() async {
        guard let client, let status = try? await client.spotifyStatus() else { return }
        linked = status.linked
        favourites = status.favourites
    }

    private func read() async {
        guard let client else { return }
        let at = Date()
        do {
            playback = try await client.playback()
            readAt = at
        } catch {}
    }

    private func reread() {
        Task {
            for delay in [Self.settle + 0.05, 1.5, 3] {
                try? await Task.sleep(for: .seconds(delay))
                await read()
            }
            await loadQueue()
        }
    }

    func loadQueue(for player: Player? = nil) async {
        switch home.backend {
        case .demo:
            queue = DemoMusic.queue(after: player.map(live)?.media ?? nowPlaying?.media)
        case .server(let client):
            if let player, !spotifyPlays(on: player) {
                queue = player.can.queue ? (try? await client.playerQueue(player.id, title: player.title)).map { [$0] } ?? [] : []
            } else if linked {
                queue = (try? await client.queue()) ?? queue
            }
        }
    }

    func loadRecent() async {
        switch home.backend {
        case .demo: recent = DemoMusic.recent
        case .server(let client):
            do {
                recent = try await client.recent()
                recentFailed = recent == nil
            } catch {
                recentFailed = true
            }
        }
    }

    func browse(_ media: MediaRef?) async throws -> BrowsePage {
        switch home.backend {
        case .demo: DemoMusic.browse(media)
        case .server(let client): try await client.browse(media)
        }
    }

    func search(_ query: String) async throws -> SearchResult {
        switch home.backend {
        case .demo: DemoMusic.search(query)
        case .server(let client): try await client.search(query)
        }
    }

    // MARK: Live players

    func spotifyPlays(on player: Player) -> Bool { Speakers.playsOn(player, playback) && Date().timeIntervalSince(readAt) < 30 }

    /// The player as Spotify reports it while Spotify plays there, with a command just sent shown done.
    func live(_ player: Player) -> Player {
        guard spotifyPlays(on: player), let playback else { return player }
        let shown = showing(playback, on: player)
        guard let sent = sent[player.id], Date().timeIntervalSince(sent.at) < Self.giveUp, readAt <= sent.settleAfter || !done(shown, sent) else { return shown }
        return predict(shown, sent)
    }

    private func showing(_ playback: Playback, on player: Player) -> Player {
        var shown = player
        shown.state = playback.playing ? "playing" : "paused"
        shown.title = playback.title
        shown.artist = playback.artist
        shown.album = playback.album
        shown.artwork = playback.artwork ?? player.artwork
        shown.position = playback.position
        shown.positionAt = ISO8601.string(readAt)
        shown.duration = playback.duration
        shown.volume = playback.volume ?? player.volume
        shown.shuffle = playback.shuffle
        shown.repeat = playback.repeat
        shown.media = playback.media
        if player.platform == "spotify" {
            shown.output = playback.speaker
            shown.can.pause = true; shown.can.seek = true; shown.can.next = true; shown.can.previous = true
            shown.can.shuffle = true; shown.can.repeat = true; shown.can.play = true; shown.can.volume = playback.volume != nil
        }
        return shown
    }

    /// What a music surface shows of `player`: nothing it plays when favourite speakers leave it out.
    func shown(_ player: Player) -> Player {
        let current = live(player)
        guard !Speakers.playsOnFavourite(current, favourites) else { return current }
        var idle = current
        idle.state = "idle"
        idle.title = nil; idle.artist = nil; idle.album = nil; idle.artwork = nil
        idle.position = nil; idle.positionAt = nil; idle.duration = nil; idle.media = nil
        if player.platform == "spotify" { idle.output = nil }
        return idle
    }

    private func predict(_ player: Player, _ sent: Sent) -> Player {
        var next = player.applying(sent.command, at: sent.at)
        if sent.command == .next, let upcoming = sent.upcoming {
            next.title = upcoming.title
            next.artist = upcoming.artist
            next.album = nil
            next.artwork = upcoming.artwork ?? next.artwork
            next.duration = upcoming.duration
            next.position = 0
            next.positionAt = ISO8601.string(sent.at)
        }
        return next
    }

    private func done(_ player: Player, _ sent: Sent) -> Bool {
        switch sent.command {
        case .next, .previous: player.media?.id != sent.from
        case .seek: true
        case .volume(let value): player.volume.map { abs($0 - value) <= 1 } ?? false
        default: player.applying(sent.command) == player
        }
    }

    /// What plays in the home now, as `useNowPlaying` picks it: Spotify when it plays on a starred speaker, or anywhere
    /// with no stars, then any speaker that plays. Spotify playing on a speaker no device matches is shown on the home's
    /// Spotify player, or its first player, which the full player then opens.
    var nowPlaying: Player? {
        let all = Speakers.players(home.snapshot?.devices ?? [])
        let players = all.filter { Speakers.playsOnFavourite($0, favourites) }
        if let playback, playback.playing, Date().timeIntervalSince(readAt) < 30 {
            let on = players.filter { Speakers.playsOn($0, playback) }
            if let player = on.first(where: { $0.platform != "spotify" }) ?? on.first { return live(player) }
            if favourites.isEmpty || Speakers.isFavourite(favourites, playback.speaker), let host = all.first(where: { $0.platform == "spotify" }) ?? all.first {
                return showing(playback, on: host)
            }
        }
        return players.first { $0.playing && $0.title != nil }
    }

    // MARK: Commands

    func send(_ player: Player, _ command: MediaCommand) async throws {
        guard let client, spotifyPlays(on: player), let control = SpotifyControl(command) else {
            return try await home.send(.mediaPlayer(player), .media(command))
        }
        let entry = Sent(command: command, at: Date(), settleAfter: .distantFuture, upcoming: queue?.first, from: live(player).media?.id)
        sent[player.id] = entry
        defer {
            if sent[player.id]?.at == entry.at { sent[player.id]?.settleAfter = Date().addingTimeInterval(Self.settle) }
            reread()
        }
        do {
            try await client.control(control)
        } catch {
            try await home.send(.mediaPlayer(player), .media(command))
        }
    }

    /// Skips ahead `count` songs, to one waiting in the queue.
    func skip(_ player: Player, count: Int) async throws {
        if let client, spotifyPlays(on: player) {
            try await client.control(SpotifyControl(skip: count))
            if let queue { self.queue = Array(queue.dropFirst(count)) }
            reread()
        } else {
            for _ in 0..<count { try await home.send(.mediaPlayer(player), .media(.next)) }
            await loadQueue(for: player)
        }
    }

    /// Plays `item` on `player` through the home's Spotify, which wakes the speaker first where it has to.
    func play(_ item: MediaItem, on player: Player, shuffle: Bool = false) async throws {
        switch home.backend {
        case .demo:
            if shuffle != (player.shuffle == true) { try await home.send(.mediaPlayer(player), .media(.shuffle(shuffle))) }
            let current = home.snapshot?.device(player.id).flatMap { if case .mediaPlayer(let e) = $0 { e } else { nil } } ?? player
            try await home.send(.mediaPlayer(current), .media(.playMedia(id: item.media.id, type: item.media.type, output: nil)))
        case .server(let client):
            try await client.play(SpotifyPlay(media: item.media, speakers: Speakers.spotifyTargets(player), device: Speakers.wakeTarget(player), shuffle: shuffle))
            reread()
            await home.refresh()
        }
    }

    /// Moves what Spotify plays now to `speaker`.
    func moveSpotify(to speaker: Player) async throws {
        guard let client else { return }
        try await client.play(SpotifyPlay(media: nil, speakers: Speakers.spotifyTargets(speaker), device: speaker.id))
        reread()
        await home.refresh()
    }

    // MARK: Favourite speakers

    func toggleFavourite(_ name: String) {
        let on = !Speakers.isFavourite(favourites, name)
        favourites = on ? favourites + [name] : favourites.filter { !Speakers.same($0, name) }
        guard let client else { return }
        Task {
            do { try await client.setFavouriteSpeaker(name, on) } catch { await loadStatus() }
        }
    }

    // MARK: Demo

    /// The demo's track ends and the next one starts, as a speaker would.
    private func advanceDemo() {
        for player in Speakers.players(home.snapshot?.devices ?? []) where player.playing {
            guard let duration = player.duration, let position = player.livePosition(), position >= duration - 0.5 else { continue }
            Task { try? await home.send(.mediaPlayer(player), .media(.next)) }
        }
    }
}
