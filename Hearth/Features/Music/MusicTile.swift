import SwiftUI

/// Now playing as a tile: Bar (4x1), Player (4x2), Album (2x2), Up next (4x2) and Recently played (4x1), as
/// `musicLayout` picks them. A tap opens the full player, zooming from the tile; holding opens the speakers.
struct MusicTile: View {
    enum Face { case bar, player, album, upNext, recent }

    let tile: Tile
    let player: Player
    @Environment(HomeStore.self) private var store
    @Environment(MusicStore.self) private var music
    @Environment(\.openTile) private var openTile
    @Environment(\.tileNamespace) private var namespace
    @Environment(\.colorScheme) private var scheme
    @State private var open: Bool
    @State private var art: LoadedArt?
    @State private var seek = SeekController()

    init(tile: Tile, player: Player) {
        self.tile = tile
        self.player = player
        _open = State(initialValue: UserDefaults.standard.string(forKey: "player") == tile.id)
    }

    private var face: Face {
        switch tile.size.description {
        case "2x2": .album
        case "4x2": tile.options.text("variant") == "upnext" ? .upNext : .player
        default: tile.options.text("variant") == "recent" ? .recent : .bar
        }
    }

    var body: some View {
        let shown = music.shown(player)
        content(shown)
            .background {
                if face != .album, let tint = art?.tint {
                    LinearGradient(colors: [tint.opacity(0.3), tint.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing).transition(.opacity)
                }
            }
            .tileSurface(.rest)
            .tileGesture(onTap: { open = true }, onHold: { openTile(tile.id) })
            .accessibilityLabel(tile.label ?? player.name)
            .artwork(shown.artwork, into: $art)
            .fullScreenCover(isPresented: $open) {
                PlayerView(playerId: player.id)
                    .environment(store)
                    .environment(music)
                    .zoomTransition(tile.id, namespace)
            }
    }

    @ViewBuilder private func content(_ shown: Player) -> some View {
        switch face {
        case .bar: bar(shown)
        case .player: inline(shown)
        case .album: album(shown)
        case .upNext: upNext(shown)
        case .recent: RecentRow(player: shown)
        }
    }

    private func transport(_ shown: Player) -> some View {
        ViewThatFits(in: .horizontal) {
            Transport(player: shown, size: .mini, onSkip: SeekController.seekable(shown) ? { side in seek.tap(side, player: shown, music: music, immediate: true) } : nil)
            Transport(player: shown, size: .mini)
            Transport(player: shown, size: .bar)
        }
    }

    private func bar(_ shown: Player) -> some View {
        HStack(spacing: 12) {
            ArtworkView(address: shown.artwork, radius: 12).aspectRatio(1, contentMode: .fit)
            TrackText(player: shown)
            Spacer(minLength: 0)
            Transport(player: shown, size: .bar)
        }
        .padding(12)
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { ProgressRail(player: shown).padding(.horizontal, 18).padding(.bottom, 7) }
    }

    private func inline(_ shown: Player) -> some View {
        GeometryReader { proxy in
            let side = min(proxy.size.height - 28, proxy.size.width * 0.42)
            HStack(spacing: 16) {
                ArtworkView(address: shown.artwork, radius: 14)
                    .frame(width: side, height: side)
                    .overlay { SeekFlash(flash: seek.flash).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) }
                    .shadow(color: (art?.tint ?? .black).opacity(0.3), radius: 12, y: 6)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        TrackText(player: shown, titleFont: .headline, detailFont: .subheadline)
                        Spacer(minLength: 0)
                    }
                    Label(Speakers.playingOn(shown), systemImage: "hifispeaker")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.top, 6)
                    Spacer(minLength: 6)
                    Timeline(player: shown, compact: true)
                    transport(shown).padding(.top, 6)
                }
            }
            .padding(14)
        }
    }

    private func album(_ shown: Player) -> some View {
        ZStack(alignment: .bottom) {
            if shown.artwork != nil {
                ArtworkView(address: shown.artwork, radius: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.15), .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(18)
            }
            VStack(alignment: .leading, spacing: 8) {
                TrackText(player: shown)
                ProgressRail(player: shown, tint: shown.artwork == nil ? .primary : .white)
                transport(shown)
            }
            .padding(14)
            .foregroundStyle(shown.artwork == nil ? Color.primary : .white)
            .environment(\.colorScheme, shown.artwork == nil ? scheme : .dark)
        }
    }

    private func upNext(_ shown: Player) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                ArtworkView(address: shown.artwork, radius: 12)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .shadow(color: (art?.tint ?? .black).opacity(0.3), radius: 10, y: 5)
                TrackText(player: shown).padding(.vertical, 8)
                Timeline(player: shown, compact: true)
                transport(shown).padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 1)
            VStack(alignment: .leading, spacing: 6) {
                Text("Up next").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                UpNextRows(player: player, limit: 3, compact: true)
                Spacer(minLength: 0)
                if shown.can.volume { VolumeSlider(player: shown) }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(14)
    }
}

/// The albums and playlists played lately, in a row: a tap plays one on this tile's speaker.
private struct RecentRow: View {
    let player: Player
    @Environment(MusicStore.self) private var music
    @State private var starting: String?
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Recently played").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Label(Speakers.playingOn(player), systemImage: "hifispeaker").font(.caption2.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            if let note {
                Text(note).font(.footnote).foregroundStyle(.secondary).frame(maxHeight: .infinity, alignment: .center)
            } else if !music.linked {
                Text("Connect Spotify in Hearth on the web to play recent albums here.").font(.footnote).foregroundStyle(.secondary).frame(maxHeight: .infinity)
            } else if let items = music.recent?.items.filter({ $0.kind == "album" || $0.kind == "playlist" }) {
                if items.isEmpty {
                    Text("Nothing played lately.").font(.footnote).foregroundStyle(.secondary).frame(maxHeight: .infinity)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(items.prefix(8)) { item in recent(item) }
                        }
                        .scrollTargetLayout()
                        .padding(.trailing, 24)
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .mask {
                        HStack(spacing: 0) {
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            } else {
                Text(music.recentFailed ? "Recent plays did not load just now." : "Loading…").font(.footnote).foregroundStyle(.secondary).frame(maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .task { if music.recent == nil { await music.loadRecent() } }
    }

    private func recent(_ item: MediaItem) -> some View {
        Button { play(item) } label: {
            HStack(spacing: 10) {
                ArtworkView(address: item.artwork, radius: 8)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { if starting == item.id { ProgressView().tint(.white) } }
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.footnote.weight(.semibold)).lineLimit(2)
                    if let subtitle = item.subtitle { Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
                .frame(width: 96, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(starting != nil || !item.playable)
        .accessibilityLabel("Play \(item.title) on \(Speakers.playingOn(player))")
    }

    private func play(_ item: MediaItem) {
        Haptics.tap()
        starting = item.id
        Task {
            do {
                try await music.play(item, on: player)
                Haptics.success()
            } catch {
                Haptics.error()
                note = error.localizedDescription
                try? await Task.sleep(for: .seconds(4))
                note = nil
            }
            starting = nil
        }
    }
}

extension View {
    @ViewBuilder func zoomTransition(_ id: String, _ namespace: Namespace.ID?) -> some View {
        if let namespace { navigationTransition(.zoom(sourceID: id, in: namespace)) } else { self }
    }
}
