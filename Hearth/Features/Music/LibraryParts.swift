import SwiftUI

typealias PlayItem = (MediaItem, Bool) -> Void

extension MediaItem {
    var opens: Bool { expandable && kind != "track" }
    var round: Bool { kind == "artist" }

    var liked: Bool { media.id.hasSuffix("liked") }

    var symbol: String {
        if liked { return "heart.fill" }
        return switch kind {
        case "album": "opticaldisc"
        case "artist": "person.fill"
        case "playlist": "music.note.list"
        default: "music.note"
        }
    }

    var kindLabel: String? {
        switch kind {
        case "album": "Album"
        case "artist": "Artist"
        case "playlist": "Playlist"
        case "track": "Song"
        default: nil
        }
    }
}

extension Animation {
    static let calm = Animation.smooth(duration: 0.32)
}

struct SectionHeader: View {
    let title: String
    var more: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.semibold))
            Spacer(minLength: 0)
            if let more {
                Button(action: more) {
                    HStack(spacing: 2) {
                        Text("See all")
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// An album, playlist, or artist as a cover with its name under it. A tap opens it; holding offers Play and Shuffle.
struct MediaCard: View {
    let item: MediaItem
    let zoom: Namespace.ID
    let onPlay: PlayItem

    var body: some View {
        NavigationLink(value: item) {
            VStack(alignment: item.round ? .center : .leading, spacing: 8) {
                ArtworkView(address: item.artwork, radius: item.round ? 999 : 12, symbol: item.symbol, liked: item.liked)
                    .aspectRatio(1, contentMode: .fit)
                    .matchedTransitionSource(id: item.id, in: zoom)
                    .shadow(color: .black.opacity(0.14), radius: 10, y: 5)
                VStack(alignment: item.round ? .center : .leading, spacing: 2) {
                    Text(item.title).font(.subheadline.weight(.medium)).lineLimit(2)
                    if let subtitle = item.subtitle ?? item.kindLabel {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .multilineTextAlignment(item.round ? .center : .leading)
                .frame(maxWidth: .infinity, alignment: item.round ? .center : .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .contextMenu {
            if item.playable {
                Button("Play", systemImage: "play") { onPlay(item, false) }
                Button("Shuffle", systemImage: "shuffle") { onPlay(item, true) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel([item.title, item.subtitle].compactMap(\.self).joined(separator: ", "))
        .accessibilityHint("Opens it")
        .accessibilityAction(named: "Play") { onPlay(item, false) }
    }
}

/// Covers in one row that scrolls sideways, each snapping to the edge.
struct Shelf: View {
    let items: [MediaItem]
    let zoom: Namespace.ID
    var width: CGFloat = 148
    let onPlay: PlayItem

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 16) {
                ForEach(items) { MediaCard(item: $0, zoom: zoom, onPlay: onPlay).frame(width: width) }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
        .padding(.horizontal, -20)
    }
}

/// Covers in rows that are always full: as many columns as fit and divide the count, or a shelf when none does.
struct CardGrid: View {
    let items: [MediaItem]
    let zoom: Namespace.ID
    let onPlay: PlayItem
    @State private var width: CGFloat?

    var body: some View {
        Group {
            if let width {
                if let count = Self.columns(items.count, width: width) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(maximum: 200), spacing: 16, alignment: .top), count: count), alignment: .leading, spacing: 22) {
                        ForEach(items) { MediaCard(item: $0, zoom: zoom, onPlay: onPlay) }
                    }
                } else {
                    Shelf(items: items, zoom: zoom, onPlay: onPlay)
                }
            } else {
                Color.clear.frame(height: 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { new in
            withTransaction(Transaction(animation: nil)) { width = new }
        }
    }

    private static func columns(_ count: Int, width: CGFloat) -> Int? {
        let most = max(1, Int((width + 16) / 152))
        if count <= most { return count }
        let fewest = max(2, Int(((width + 16) / 216).rounded(.up)))
        return stride(from: most, through: fewest, by: -1).first { count % $0 == 0 }
    }
}

/// A song in a list: its number or cover, title and artist, and its length, or bars while it plays.
struct TrackRow: View {
    let item: MediaItem
    var number: Int?
    var art = true
    let playing: Bool
    let paused: Bool
    let onPlay: () -> Void

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 12) {
                if let number {
                    ZStack {
                        if playing { PlayingBars(paused: paused) } else { Text("\(number)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
                    }
                    .frame(width: 24)
                }
                if art {
                    ArtworkView(address: item.artwork, radius: 6, symbol: item.symbol, liked: item.liked)
                        .frame(width: 44, height: 44)
                        .overlay {
                            if playing, number == nil {
                                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.black.opacity(0.4))
                                PlayingBars(paused: paused).foregroundStyle(.white)
                            }
                        }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.body.weight(playing ? .semibold : .regular))
                        .foregroundStyle(playing ? Color.accentColor : .primary)
                        .lineLimit(1)
                    if let subtitle = item.subtitle { Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 8)
                if let duration = item.duration {
                    Text(Clock.string(duration)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                } else if item.opens {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, art ? 6 : 11)
            .background {
                if playing { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(!item.playable)
        .accessibilityLabel("\(item.title)\(item.subtitle.map { ", \($0)" } ?? "")\(playing ? ", playing" : "")")
        .accessibilityHint("Plays it")
    }
}

/// Three bars that rise and fall while music plays, and rest when it pauses.
struct PlayingBars: View {
    let paused: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: paused)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { bar in
                    let level = paused ? 0.35 : 0.35 + 0.65 * abs(sin(time * (2.1 + Double(bar) * 0.7) + Double(bar)))
                    Capsule().frame(width: 3, height: 14 * level)
                }
            }
            .frame(height: 14, alignment: .bottom)
        }
        .foregroundStyle(Color.accentColor)
        .accessibilityHidden(true)
    }
}

/// Grey stand-ins while a shelf, grid, or list loads, breathing slowly.
struct LoadingCards: View {
    var count = 4
    var width: CGFloat = 148

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(0..<count, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 8) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).aspectRatio(1, contentMode: .fit)
                    Capsule().frame(width: width * 0.7, height: 10)
                    Capsule().frame(width: width * 0.45, height: 8)
                }
                .frame(width: width)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .breathing()
        .accessibilityLabel("Loading")
    }
}

struct LoadingRows: View {
    var count = 5

    var body: some View {
        VStack(spacing: 14) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().frame(width: 150, height: 10)
                        Capsule().frame(width: 90, height: 8)
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
            }
        }
        .breathing()
        .accessibilityLabel("Loading")
    }
}

private struct Breathing: ViewModifier {
    @State private var dim = false

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Color.primary.opacity(0.1))
            .animation(.easeInOut(duration: 1.1).repeatForever()) { $0.opacity(dim ? 0.5 : 1) }
            .onAppear { dim = true }
    }
}

extension View {
    func breathing() -> some View { modifier(Breathing()) }
}

/// A quiet note in place of content: what happened, and a way to try again when that helps.
struct LibraryNote: View {
    let title: String
    var text: String?
    var symbol = "music.note"
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 26, weight: .medium)).foregroundStyle(.secondary).padding(.bottom, 4)
            Text(title).font(.headline)
            if let text { Text(text).font(.subheadline).foregroundStyle(.secondary) }
            if let retry {
                Button("Try again", systemImage: "arrow.clockwise", action: retry).buttonStyle(.glass).padding(.top, 6)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
    }
}
