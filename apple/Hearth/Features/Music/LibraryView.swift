import SwiftUI

/// The home's Spotify: search, and what played lately, the playlists, and the albums. A pick plays on the chosen speaker.
struct LibraryView: View {
    let player: Player
    @Environment(MusicStore.self) private var music
    @Environment(\.dismiss) private var dismiss
    @State private var shelf = Shelf.recent
    @State private var query = ""
    @State private var path: [MediaItem] = []
    @State private var status: String?

    enum Shelf: String, CaseIterable, Identifiable {
        case recent = "Recent", playlists = "Playlists", albums = "Albums"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if !music.linked {
                    ContentUnavailableView("Connect Spotify", systemImage: "music.note.list", description: Text("Connect Spotify in Hearth's settings on the web to play your library here."))
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                                Picker("Show", selection: $shelf) {
                                    ForEach(Shelf.allCases) { Text($0.rawValue).tag($0) }
                                }
                                .pickerStyle(.segmented)
                                switch shelf {
                                case .recent: RecentShelf(player: player, onPlay: play)
                                case .playlists: BrowseShelf(media: nil, player: player, onPlay: play)
                                case .albums: BrowseShelf(media: MediaRef(id: "hearth:albums", type: "folder"), player: player, onPlay: play)
                                }
                            } else {
                                SearchShelf(query: query, player: player, onPlay: play)
                            }
                        }
                        .padding(20)
                    }
                    .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "What do you want to play?")
                    .navigationDestination(for: MediaItem.self) { item in CollectionView(item: item, player: player, onPlay: play) }
                }
            }
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                if let status {
                    Text(status)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        ScrollView { SpeakerPicker(player: player).padding(20) }.navigationTitle("Play on")
                    } label: {
                        Label(Speakers.playingOn(music.live(player)), systemImage: "hifispeaker").labelStyle(.titleAndIcon).font(.subheadline)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } }
            }
        }
    }

    private func play(_ item: MediaItem, _ shuffle: Bool) {
        Haptics.tap()
        let place = Speakers.playingOn(music.live(player))
        withAnimation { status = "Starting \(item.title) on \(place)…" }
        Task {
            do {
                try await music.play(item, on: player, shuffle: shuffle)
                Haptics.success()
                dismiss()
            } catch {
                Haptics.error()
                withAnimation { status = error.localizedDescription }
                try? await Task.sleep(for: .seconds(4))
                withAnimation { status = nil }
            }
        }
    }
}

private typealias Play = (MediaItem, Bool) -> Void

private struct SectionTitle: View {
    let title: String
    var body: some View { Text(title).font(.title3.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading) }
}

private struct RecentShelf: View {
    let player: Player
    let onPlay: Play
    @Environment(MusicStore.self) private var music

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let recent = music.recent {
                if recent.items.isEmpty, recent.tracks.isEmpty {
                    Text("Nothing played lately.").foregroundStyle(.secondary)
                }
                if !recent.items.isEmpty { CardGrid(items: recent.items, onPlay: onPlay) }
                if !recent.tracks.isEmpty {
                    SectionTitle(title: "Songs")
                    TrackRows(items: recent.tracks, player: player, onPlay: onPlay)
                }
            } else if music.recentFailed {
                Text("Spotify did not say what played lately. Connect Spotify again in Hearth's settings on the web if this keeps happening.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
            }
        }
        .task { await music.loadRecent() }
    }
}

private struct BrowseShelf: View {
    let media: MediaRef?
    let player: Player
    let onPlay: Play
    @Environment(MusicStore.self) private var music
    @State private var page: BrowsePage?
    @State private var error: String?

    var body: some View {
        Group {
            if let page {
                let items = page.items.filter { !$0.isFolder && $0.kind != "other" }
                if items.isEmpty { Text(page.note ?? "Nothing in here yet.").foregroundStyle(.secondary) } else { CardGrid(items: items, onPlay: onPlay) }
            } else if let error {
                Text(error).font(.subheadline).foregroundStyle(.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
            }
        }
        .task(id: media) {
            do { page = try await music.browse(media) } catch { self.error = error.localizedDescription }
        }
    }
}

private struct SearchShelf: View {
    let query: String
    let player: Player
    let onPlay: Play
    @Environment(MusicStore.self) private var music
    @State private var result: SearchResult?
    @State private var error: String?

    private static let sections = [("track", "Songs"), ("artist", "Artists"), ("album", "Albums"), ("playlist", "Playlists")]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let result {
                if let top = result.top {
                    SectionTitle(title: "Top result")
                    if top.kind == "track" { TrackRows(items: [top], player: player, onPlay: onPlay) } else { CardGrid(items: [top], onPlay: onPlay) }
                }
                ForEach(Self.sections, id: \.0) { kind, title in
                    if let items = result.sections[kind]?.filter({ $0 != result.top }), !items.isEmpty {
                        SectionTitle(title: title)
                        if kind == "track" { TrackRows(items: Array(items.prefix(6)), player: player, onPlay: onPlay) } else { CardGrid(items: Array(items.prefix(6)), onPlay: onPlay) }
                    }
                }
                if result.top == nil { Text("Nothing found for “\(query)”.").foregroundStyle(.secondary) }
            } else if let error {
                Text(error).font(.subheadline).foregroundStyle(.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
            }
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            do { result = try await music.search(query.trimmingCharacters(in: .whitespaces)); error = nil } catch is CancellationError {} catch { self.error = error.localizedDescription }
        }
    }
}

/// Albums, playlists, and artists as covers; a tap opens one, and its play button starts it.
private struct CardGrid: View {
    let items: [MediaItem]
    let onPlay: Play

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 220), spacing: 16)], alignment: .leading, spacing: 18) {
            ForEach(items) { item in
                NavigationLink(value: item) {
                    VStack(alignment: .leading, spacing: 8) {
                        ArtworkView(address: item.artwork, radius: item.kind == "artist" ? 200 : 12)
                            .aspectRatio(1, contentMode: .fit)
                            .overlay(alignment: .bottomTrailing) {
                                if item.playable {
                                    Button { onPlay(item, false) } label: {
                                        Image(systemName: "play.fill").font(.system(size: 15)).frame(width: 38, height: 38)
                                    }
                                    .buttonStyle(.plain)
                                    .glassEffect(.regular.interactive(), in: .circle)
                                    .padding(8)
                                    .accessibilityLabel("Play \(item.title)")
                                }
                            }
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(.subheadline.weight(.medium)).lineLimit(1)
                            Text(item.subtitle ?? item.kind.capitalized).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if item.playable {
                        Button("Play", systemImage: "play") { onPlay(item, false) }
                        Button("Shuffle", systemImage: "shuffle") { onPlay(item, true) }
                    }
                }
            }
        }
    }
}

private struct TrackRows: View {
    let items: [MediaItem]
    let player: Player
    let onPlay: Play
    @Environment(MusicStore.self) private var music

    var body: some View {
        let current = music.live(player)
        VStack(spacing: 4) {
            ForEach(items) { item in
                let playing = current.media?.id == item.media.id || (current.title != nil && current.title == item.title)
                Button { onPlay(item, false) } label: {
                    HStack(spacing: 12) {
                        ArtworkView(address: item.artwork, radius: 6).frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(.body.weight(playing ? .semibold : .regular)).lineLimit(1)
                            if let subtitle = item.subtitle { Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        Spacer(minLength: 0)
                        if playing {
                            Image(systemName: "waveform").symbolEffect(.variableColor.iterative, isActive: current.playing).foregroundStyle(.secondary)
                        } else if let duration = item.duration {
                            Text(Clock.string(duration)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!item.playable)
                .accessibilityLabel("Play \(item.title)\(item.subtitle.map { " by \($0)" } ?? "")")
            }
        }
    }
}

/// An album, playlist, or artist opened: its cover with Play and Shuffle, then what is inside.
private struct CollectionView: View {
    let item: MediaItem
    let player: Player
    let onPlay: Play
    @Environment(MusicStore.self) private var music
    @State private var page: BrowsePage?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .bottom, spacing: 18) {
                    ArtworkView(address: item.artwork, radius: item.kind == "artist" ? 200 : 14)
                        .frame(width: 150, height: 150)
                        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.kind.capitalized).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(page?.title ?? item.title).font(.title2.weight(.semibold)).lineLimit(2)
                        if let subtitle = item.subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
                        if item.playable {
                            HStack(spacing: 10) {
                                Button { onPlay(item, false) } label: { Label("Play", systemImage: "play.fill") }.buttonStyle(.glassProminent).tint(Color(uiColor: .label)).foregroundStyle(Color(uiColor: .systemBackground))
                                Button { onPlay(item, true) } label: { Label("Shuffle", systemImage: "shuffle") }.buttonStyle(.glass)
                            }
                            .padding(.top, 4)
                        }
                    }
                }
                if let page {
                    let tracks = page.items.filter { $0.kind == "track" }.map { child in
                        var child = child
                        if child.subtitle == item.title { child.subtitle = nil }
                        return child
                    }
                    let cards = page.items.filter { $0.kind != "track" }
                    if page.items.isEmpty { Text(page.note ?? "Nothing in here yet.").foregroundStyle(.secondary) }
                    if !cards.isEmpty { CardGrid(items: cards, onPlay: onPlay) }
                    if !tracks.isEmpty { TrackRows(items: tracks, player: player, onPlay: onPlay) }
                } else if let error {
                    Text(error).foregroundStyle(.secondary)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                }
            }
            .padding(20)
        }
        .navigationTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { page = try await music.browse(item.media) } catch { self.error = error.localizedDescription }
        }
    }
}
