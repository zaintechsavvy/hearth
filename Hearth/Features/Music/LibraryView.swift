import SwiftUI

/// The home's music: Spotify, Music Assistant, and each Jellyfin server, one at a time behind a switcher. Each has a
/// search, the playlists, and the albums, each opening to its songs; Spotify also has what played lately. A Spotify
/// pick plays on the chosen speaker through Spotify Connect; the others play on the speaker chosen in the toolbar.
/// `onSpeakers` switches the player's panel to the speakers; without it they push here. `zooms`
/// opens a collection from its cover, which only the drawer beside the player can do: inside a sheet the zoom cuts.
struct LibraryView: View {
    let player: Player
    var onSpeakers: (() -> Void)?
    var zooms = false
    let onClose: () -> Void
    @Environment(MusicStore.self) private var music
    @Environment(HomeStore.self) private var store
    @State private var picked: String?
    @State private var query = UserDefaults.standard.string(forKey: "librarySearch") ?? ""
    @State private var path = NavigationPath(UserDefaults.standard.string(forKey: "libraryOpen").flatMap(DemoMusic.collection).map { [$0] } ?? [])
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if music.linked || music.source.kind != .spotify {
                    LibraryHome(player: player, query: $query, zoom: zoom, onPlay: play)
                } else {
                    ContentUnavailableView {
                        Label("Connect Spotify", systemImage: "music.note.list")
                    } description: {
                        Text("Connect Spotify in Hearth's settings on the web to play your library here.")
                    } actions: {
                        ForEach(music.sources.dropFirst()) { source in
                            Button("Open \(source.name)") { withAnimation(.calm) { music.choose(source) } }
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(role: .close, action: onClose) }
                ToolbarItem(placement: .topBarTrailing) { if music.source.kind == .spotify { speakerButton } else { targetMenu } }
            }
            .navigationDestination(for: MediaItem.self) { item in
                CollectionView(item: item, player: player, zoom: zoom, onPlay: play)
                    .zoomTransition(item.id, zooms ? zoom : nil)
            }
            .navigationDestination(for: String.self) { _ in
                ScrollView { SpeakerPicker(player: player).padding(20) }
                    .navigationTitle("Play on")
                    .navigationBarTitleDisplayMode(.inline)
                    .containerBackground(.clear, for: .navigation)
            }
            .containerBackground(.clear, for: .navigation)
        }
        .background { Color(uiColor: .systemBackground).ignoresSafeArea() }
        .safeAreaInset(edge: .bottom) {
            if let start = music.start, start.key == "library" {
                SpotifyStartStatus(start: start, onCancel: music.cancelStart)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .rect(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.calm, value: music.start)
    }

    private var speakerButton: some View {
        let place = Speakers.playingOn(music.live(player))
        let label = HStack(spacing: 6) {
            Image(systemName: "hifispeaker")
            Text(place).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 6)
        .frame(maxWidth: 220)
        return Group {
            if let onSpeakers {
                Button(action: onSpeakers) { label }
            } else {
                NavigationLink(value: "speakers") { label }
            }
        }
        .accessibilityLabel("Playing on \(place). Choose where it plays")
    }

    private var target: Player? {
        let devices = store.snapshot?.devices ?? []
        let source = music.source
        return source.speakers(devices).first { $0.id == picked } ?? source.target(for: player, devices: devices)
    }

    /// Where a Music Assistant or Jellyfin pick plays, chosen from the speakers the library can play on.
    private var targetMenu: some View {
        let speakers = music.source.speakers(store.snapshot?.devices ?? [])
        let place = target?.name ?? "Choose a speaker"
        return Menu {
            Picker("Play on", selection: Binding(get: { target?.id }, set: { picked = $0 })) {
                ForEach(speakers, id: \.id) { speaker in
                    Label(speaker.name, systemImage: "hifispeaker").tag(Optional(speaker.id))
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "hifispeaker")
                Text(place).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 6)
            .frame(maxWidth: 220)
        }
        .disabled(speakers.isEmpty)
        .accessibilityLabel("Playing on \(place). Choose where it plays")
    }

    private func play(_ item: MediaItem, _ shuffle: Bool) {
        Haptics.tap()
        let source = music.source
        guard source.kind != .spotify else { return music.play(item, on: player, shuffle: shuffle, key: "library") }
        guard let target else { return Haptics.error() }
        music.play(item, from: source, on: target, shuffle: shuffle, key: "library")
    }
}

/// The library's first page: the search field over either the results or the shelves.
private struct LibraryHome: View {
    let player: Player
    @Binding var query: String
    let zoom: Namespace.ID
    let onPlay: PlayItem
    @Environment(MusicStore.self) private var music
    @FocusState private var searching: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    private var sourceChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(music.sources) { source in
                    let on = source.id == music.source.id
                    Button { withAnimation(.calm) { music.choose(source) } } label: {
                        Text(source.name)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .foregroundStyle(on ? Color(uiColor: .systemBackground) : .primary)
                            .background(on ? Color(uiColor: .label) : Color.primary.opacity(0.07), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -20)
        .accessibilityLabel("Library")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                if music.sources.count > 1 { sourceChips }
                if trimmed.isEmpty {
                    if music.source.kind == .spotify { RecentSection(player: player, zoom: zoom, onPlay: onPlay) }
                    BrowseSections(zoom: zoom, onPlay: onPlay).id(music.source.id)
                } else {
                    SearchResults(query: trimmed, player: player, zoom: zoom, onPlay: onPlay).id(music.source.id)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .top, spacing: 0) { field }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.body.weight(.medium)).foregroundStyle(.secondary)
            TextField("What do you want to play?", text: $query)
                .accessibilityLabel("Search \(music.source.name)")
                .focused($searching)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear the search")
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16, style: .continuous))
        .contentShape(.rect)
        .onTapGesture { searching = true }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .animation(.calm, value: query.isEmpty)
    }
}

private struct RecentSection: View {
    let player: Player
    let zoom: Namespace.ID
    let onPlay: PlayItem
    @Environment(MusicStore.self) private var music

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Recent")
            if let recent = music.recent {
                if recent.items.isEmpty, recent.tracks.isEmpty {
                    Text("Nothing played lately.").font(.subheadline).foregroundStyle(.secondary)
                }
                if !recent.items.isEmpty { Shelf(items: recent.items, zoom: zoom, onPlay: onPlay) }
                if !recent.tracks.isEmpty { Tracks(items: Array(recent.tracks.prefix(5)), player: player, onPlay: onPlay).padding(.top, 6) }
            } else if music.recentFailed {
                LibraryNote(title: "Recent plays did not load", text: "Connect Spotify again in Hearth's settings on the web if this keeps happening.", symbol: "clock.arrow.circlepath") {
                    Task { await music.loadRecent() }
                }
            } else {
                LoadingCards()
            }
        }
        .task { await music.loadRecent() }
    }
}

/// The playlists, and the albums from the library's Albums folder, as grids of covers.
private struct BrowseSections: View {
    let zoom: Namespace.ID
    let onPlay: PlayItem
    @Environment(MusicStore.self) private var music
    @State private var playlists: [MediaItem]?
    @State private var albums: [MediaItem]?
    @State private var artists: [MediaItem]?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            if failed {
                LibraryNote(title: "Your library did not open", text: "\(music.source.name) did not answer just now.", symbol: "exclamationmark.triangle") { failed = false }
            } else {
                section("Playlists", playlists, empty: "No playlists yet.")
                section("Albums", albums, empty: "No saved albums yet.")
                if let artists { section("Artists", artists, empty: "No artists yet.") }
            }
        }
        .task(id: failed) {
            guard !failed else { return }
            await load()
        }
    }

    private func section(_ title: String, _ items: [MediaItem]?, empty: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title)
            if let items {
                if items.isEmpty { Text(empty).font(.subheadline).foregroundStyle(.secondary) } else { CardGrid(items: items, zoom: zoom, onPlay: onPlay) }
            } else {
                LoadingCards(count: 3)
            }
        }
    }

    private func load() async {
        do {
            let top = try await music.browse(nil)
            let folder = top.items.first { $0.isFolder && $0.media.id == "hearth:albums" }
            let artistFolder = top.items.first { $0.isFolder && $0.media.id == "hearth:artists" }
            playlists = top.items.filter { !$0.isFolder && $0.kind != "other" }
            albums = if let folder { try await music.browse(folder.media).items } else { [] }
            artists = if let artistFolder { try await music.browse(artistFolder.media).items } else { nil }
        } catch is CancellationError {
        } catch {
            failed = true
        }
    }
}

private struct SearchResults: View {
    enum Kind: String, CaseIterable, Identifiable {
        case top, track, artist, album, playlist
        var id: String { rawValue }
        var title: String {
            switch self {
            case .top: "Top"
            case .track: "Songs"
            case .artist: "Artists"
            case .album: "Albums"
            case .playlist: "Playlists"
            }
        }
    }

    let query: String
    let player: Player
    let zoom: Namespace.ID
    let onPlay: PlayItem
    @Environment(MusicStore.self) private var music
    @State private var kind = Kind.top
    @State private var result: SearchResult?
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            chips
            if let result {
                content(result).opacity(loading ? 0.55 : 1)
            } else if let error {
                LibraryNote(title: "Search did not work", text: error, symbol: "exclamationmark.magnifyingglass") {
                    self.error = nil
                    Task { await run() }
                }
            } else {
                LoadingRows(count: 4)
            }
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            await run()
        }
    }

    private func run() async {
        loading = true
        defer { loading = false }
        do {
            let found = try await music.search(query)
            withAnimation(.calm) {
                result = found
                error = nil
            }
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Kind.allCases) { option in
                    Button { withAnimation(.calm) { kind = option } } label: {
                        Text(option.title)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .foregroundStyle(kind == option ? Color(uiColor: .systemBackground) : .primary)
                            .background(kind == option ? Color(uiColor: .label) : Color.primary.opacity(0.07), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(kind == option ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -20)
    }

    @ViewBuilder private func content(_ result: SearchResult) -> some View {
        let sections = result.sections.mapValues { $0.filter { $0 != result.top } }
        if result.top == nil, sections.values.allSatisfy(\.isEmpty) {
            LibraryNote(title: "Nothing found for “\(query)”", text: "Check the spelling, or try fewer words.", symbol: "magnifyingglass")
        } else if kind == .top {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 20) {
                    topResult(result.top).frame(width: 260)
                    songs(sections["track"])
                }
                VStack(alignment: .leading, spacing: 24) {
                    topResult(result.top)
                    songs(sections["track"])
                }
            }
            ForEach([Kind.artist, .album, .playlist]) { shelf in
                if let items = sections[shelf.rawValue], !items.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: shelf.title) { withAnimation(.calm) { kind = shelf } }
                        Shelf(items: items, zoom: zoom, onPlay: onPlay)
                    }
                }
            }
        } else if let items = result.sections[kind.rawValue], !items.isEmpty {
            if kind == .track { Tracks(items: items, player: player, onPlay: onPlay) } else { CardGrid(items: items, zoom: zoom, onPlay: onPlay) }
        } else {
            LibraryNote(title: "No \(kind.title.lowercased()) for “\(query)”", symbol: "magnifyingglass")
        }
    }

    @ViewBuilder private func topResult(_ item: MediaItem?) -> some View {
        if let item {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Top result")
                TopResultCard(item: item, zoom: zoom, onPlay: onPlay)
            }
        }
    }

    @ViewBuilder private func songs(_ items: [MediaItem]?) -> some View {
        if let items, !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Songs", more: items.count > 4 ? { withAnimation(.calm) { kind = .track } } : nil)
                Tracks(items: Array(items.prefix(4)), player: player, onPlay: onPlay)
            }
            .frame(minWidth: 280, maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The search's best match, large: a song plays on tap, anything else opens.
private struct TopResultCard: View {
    let item: MediaItem
    let zoom: Namespace.ID
    let onPlay: PlayItem

    var body: some View {
        Group {
            if item.opens {
                NavigationLink(value: item) { card }
            } else {
                Button { onPlay(item, false) } label: { card }
            }
        }
        .buttonStyle(PressStyle())
        .overlay(alignment: .bottomTrailing) {
            if item.playable {
                Button { onPlay(item, false) } label: {
                    Image(systemName: "play.fill").font(.system(size: 18, weight: .semibold)).frame(width: 50, height: 50)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color(uiColor: .systemBackground))
                .background(Color(uiColor: .label), in: .circle)
                .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
                .padding(16)
                .accessibilityLabel("Play \(item.title)")
            }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            ArtworkView(address: item.artwork, radius: item.round ? 999 : 12, symbol: item.symbol, liked: item.liked)
                .frame(width: 104, height: 104)
                .matchedTransitionSource(id: item.id, in: zoom)
                .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
                .padding(.bottom, 10)
            Text(item.title).font(.title2.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
            HStack(spacing: 8) {
                if let kind = item.kindLabel {
                    Text(kind).font(.caption.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 3).background(Color.primary.opacity(0.1), in: .capsule)
                }
                if let subtitle = item.subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(.trailing, 60)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 20, style: .continuous))
        .contentShape(.rect)
    }
}

/// Songs as rows, the one playing now marked.
struct Tracks: View {
    let items: [MediaItem]
    let player: Player
    var numbered = false
    var art = true
    let onPlay: PlayItem
    @Environment(MusicStore.self) private var music

    var body: some View {
        let current = music.live(player)
        LazyVStack(spacing: 2) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                TrackRow(item: item, number: numbered ? index + 1 : nil, art: art, playing: Self.plays(item, current), paused: !current.playing) { onPlay(item, false) }
            }
        }
        .padding(.horizontal, -10)
    }

    static func plays(_ item: MediaItem, _ player: Player) -> Bool {
        player.media?.id == item.media.id || (item.kind == "track" && player.title != nil && player.title == item.title)
    }
}
