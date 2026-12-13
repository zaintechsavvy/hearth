import SwiftUI

/// An album, playlist, or artist opened: a large cover over a wash of its colour, Play and Shuffle, then what is inside.
struct CollectionView: View {
    let item: MediaItem
    let player: Player
    let zoom: Namespace.ID
    let onPlay: PlayItem
    @Environment(MusicStore.self) private var music
    @Environment(\.colorScheme) private var scheme
    @State private var page: BrowsePage?
    @State private var error: String?
    @State private var art: LoadedArt?
    @State private var width: CGFloat = 400
    @State private var scrolled = false

    private var wide: Bool { width > 540 }
    private var title: String { page.map(\.title).flatMap { $0.isEmpty ? nil : $0 } ?? item.title }
    private var tracks: [MediaItem] {
        (page?.items ?? []).filter { $0.kind == "track" }.map { child in
            var child = child
            if child.subtitle == item.subtitle, item.kind == "album" { child.subtitle = nil }
            return child
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                content
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .background(alignment: .top) { wash }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > (wide ? 150 : 300) } action: { _, past in
            withAnimation(.calm) { scrolled = past }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(title).font(.headline).lineLimit(1).opacity(scrolled ? 1 : 0)
            }
        }
        .containerBackground(.clear, for: .navigation)
        .artwork(item.artwork, into: $art)
        .task {
            do { page = try await music.browse(item.media) } catch is CancellationError {} catch { self.error = error.localizedDescription }
        }
    }

    private var wash: some View {
        LinearGradient(colors: [(art?.tint ?? .clear).opacity(scheme == .dark ? 0.4 : 0.32), .clear], startPoint: .top, endPoint: .bottom)
            .frame(height: wide ? 420 : 560)
            .padding(.horizontal, -20)
            .padding(.top, -200)
            .allowsHitTesting(false)
    }

    @ViewBuilder private var header: some View {
        if wide {
            HStack(alignment: .bottom, spacing: 22) {
                cover(side: 180)
                details(alignment: .leading)
            }
            .padding(.top, 8)
        } else {
            VStack(spacing: 18) {
                cover(side: min(width - 120, 240))
                details(alignment: .center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
    }

    private func cover(side: CGFloat) -> some View {
        ArtworkView(address: item.artwork, radius: item.round ? 999 : 16, symbol: item.symbol, liked: item.liked)
            .frame(width: side, height: side)
            .shadow(color: (art?.tint ?? .black).opacity(scheme == .dark ? 0.45 : 0.35), radius: 22, y: 12)
            .accessibilityHidden(true)
    }

    private func details(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 6) {
            if let kind = item.kindLabel {
                Text(kind).font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            }
            Text(title).font((wide ? Font.largeTitle : .title).weight(.bold)).lineLimit(2).minimumScaleFactor(0.8)
            Text(byline).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).contentTransition(.opacity)
            if item.playable { actions(fill: alignment == .center).padding(.top, 10) }
        }
        .multilineTextAlignment(alignment == .center ? .center : .leading)
        .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
    }

    private var byline: String {
        var parts = [item.subtitle].compactMap(\.self)
        if !tracks.isEmpty, item.kind != "artist" {
            parts.append(tracks.count == 1 ? "1 song" : "\(tracks.count) songs")
            let minutes = Int((tracks.compactMap(\.duration).reduce(0, +) / 60).rounded())
            if minutes > 0 { parts.append(minutes >= 60 ? "\(minutes / 60) hr \(minutes % 60) min" : "\(minutes) min") }
        }
        return parts.isEmpty ? " " : parts.joined(separator: " · ")
    }

    private func actions(fill: Bool) -> some View {
        HStack(spacing: 10) {
            Button { onPlay(item, false) } label: {
                Label("Play", systemImage: "play.fill").frame(maxWidth: fill ? .infinity : nil).padding(.horizontal, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(.primary)
            .foregroundStyle(Color(uiColor: .systemBackground))
            Button { onPlay(item, true) } label: {
                Label("Shuffle", systemImage: "shuffle").frame(maxWidth: fill ? .infinity : nil).padding(.horizontal, 6)
            }
            .buttonStyle(.glass)
        }
        .font(.body.weight(.semibold))
        .controlSize(.large)
        .frame(maxWidth: fill ? 360 : nil)
    }

    @ViewBuilder private var content: some View {
        if let page {
            let cards = page.items.filter { $0.kind != "track" && !$0.isFolder }
            if page.items.isEmpty {
                LibraryNote(title: "Nothing in here yet", text: page.note, symbol: item.symbol)
            }
            if item.kind == "artist" {
                if !tracks.isEmpty {
                    SectionHeader(title: "Popular")
                    Tracks(items: tracks, player: player, numbered: true, onPlay: onPlay).transition(.opacity)
                }
                if !cards.isEmpty {
                    SectionHeader(title: "Albums")
                    CardGrid(items: cards, zoom: zoom, onPlay: onPlay)
                }
            } else {
                if !cards.isEmpty {
                    CardGrid(items: cards, zoom: zoom, onPlay: onPlay)
                }
                if !tracks.isEmpty {
                    Tracks(items: tracks, player: player, numbered: true, art: item.kind != "album", onPlay: onPlay)
                        .transition(.opacity)
                }
            }
        } else if let error {
            LibraryNote(title: "That did not open", text: error, symbol: "exclamationmark.triangle") {
                self.error = nil
                Task { do { page = try await music.browse(item.media) } catch { self.error = error.localizedDescription } }
            }
        } else {
            LoadingRows()
        }
    }
}
