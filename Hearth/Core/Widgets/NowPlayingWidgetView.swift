import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// What plays on a starred speaker: the cover, the title and artist, play or pause, and skip.
struct NowPlayingWidgetView: View {
    struct Content: Sendable {
        var player: Player
        var cover: Data?
    }

    let entry: WidgetEntry<Content>
    let family: WidgetFamily

    var body: some View {
        if let content = entry.content {
            let cover = content.cover.flatMap(UIImage.init(data:))
            Group {
                if family == .systemSmall { small(content, cover) } else { medium(content, cover) }
            }
            .containerBackground(for: .widget) {
                ZStack {
                    WidgetSurface()
                    if let cover { Image(uiImage: cover).resizable().scaledToFill().blur(radius: 40).opacity(0.45).transition(.opacity) }
                }
            }
        } else {
            WidgetMessage(text: entry.message ?? "Nothing is playing.", symbol: "music.note").widgetSurface()
        }
    }

    private func small(_ content: Content, _ cover: UIImage?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                CoverArt(image: cover).frame(width: 62, height: 62)
                Spacer(minLength: 4)
                PlayButton(player: content.player, size: 38)
            }
            Spacer(minLength: 6)
            Titles(player: content.player, compact: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ content: Content, _ cover: UIImage?) -> some View {
        HStack(spacing: 14) {
            CoverArt(image: cover).aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 0) {
                Titles(player: content.player, compact: false)
                Spacer(minLength: 6)
                HStack(spacing: 14) {
                    if content.player.can.previous { SkipButton(player: content.player, action: .previous) }
                    PlayButton(player: content.player, size: 42)
                    if content.player.can.next { SkipButton(player: content.player, action: .next) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CoverArt: View {
    let image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
            } else {
                ZStack {
                    Color.primary.opacity(0.08)
                    Image(systemName: "music.note").font(.title2).foregroundStyle(.secondary)
                }
            }
        }
        .clipShape(.rect(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
        .transition(.opacity)
    }
}

private struct Titles: View {
    let player: Player
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(player.title ?? "Not playing").font(compact ? .subheadline.weight(.semibold) : .headline).lineLimit(compact ? 1 : 2).contentTransition(.interpolate)
            if let artist = player.artist { Text(artist).font(compact ? .caption : .subheadline).foregroundStyle(.secondary).lineLimit(1).contentTransition(.interpolate) }
            if !compact {
                Label(Speakers.playingOn(player), systemImage: "hifispeaker.fill").font(.caption).foregroundStyle(.secondary).lineLimit(1).padding(.top, 3)
            }
        }
        .invalidatableContent()
    }
}

private struct PlayButton: View {
    let player: Player
    let size: CGFloat

    var body: some View {
        Button(intent: MediaButtonIntent(speaker: DeviceItem(.mediaPlayer(player)), action: player.playing ? .pause : .play)) {
            WidgetIconLabel(symbol: player.playing ? "pause.fill" : "play.fill", size: size, prominent: true).contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.playing ? "Pause" : "Play")
    }
}

private struct SkipButton: View {
    let player: Player
    let action: MediaButtonIntent.Action

    var body: some View {
        Button(intent: MediaButtonIntent(speaker: DeviceItem(.mediaPlayer(player)), action: action)) {
            Image(systemName: action == .next ? "forward.fill" : "backward.fill").font(.title3).frame(width: 36, height: 36).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action == .next ? "Next" : "Previous")
    }
}
