import SwiftUI

/// What plays after this: Spotify's own queue while Spotify plays here, otherwise the player's next song. A tap skips ahead to it.
struct UpNextRows: View {
    let player: Player
    var limit = 20
    var compact = false
    @Environment(MusicStore.self) private var music
    @State private var skipping = false

    var body: some View {
        let current = music.live(player)
        Group {
            if let queue = music.queue, !queue.isEmpty {
                VStack(spacing: 2) {
                    ForEach(Array(queue.prefix(limit).enumerated()), id: \.offset) { index, track in
                        Button { skip(index) } label: { row(track) }
                            .buttonStyle(PressStyle())
                            .disabled(skipping || !current.can.next)
                            .accessibilityLabel("Play \(track.title)\(track.artist.map { " by \($0)" } ?? "")")
                    }
                }
                .padding(.horizontal, compact ? 0 : -10)
            } else if music.queue == nil, !compact {
                LoadingRows(count: 4)
            } else {
                Text(music.queue == nil ? "Asking what plays next…" : current.title == nil ? "Play something to see what follows." : "Nothing is queued after this.")
                    .font(compact ? .footnote : .subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: current.media?.id) { await music.loadQueue(for: player) }
    }

    private func row(_ track: QueuedTrack) -> some View {
        HStack(spacing: compact ? 10 : 12) {
            ArtworkView(address: track.artwork, radius: 6).frame(width: compact ? 34 : 44, height: compact ? 34 : 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title).font(compact ? .footnote.weight(.medium) : .body).lineLimit(1)
                if let artist = track.artist { Text(artist).font(compact ? .caption : .footnote).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if !compact, let duration = track.duration { Text(Clock.string(duration)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, compact ? 0 : 10)
        .padding(.vertical, compact ? 2 : 6)
        .contentShape(Rectangle())
    }

    private func skip(_ index: Int) {
        Haptics.tap()
        skipping = true
        Task {
            try? await music.skip(player, count: index + 1)
            skipping = false
        }
    }
}

struct UpNextView: View {
    let player: Player
    let onClose: () -> Void
    @Environment(MusicStore.self) private var music

    var body: some View {
        let current = music.live(player)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if current.title != nil {
                        Text("Now playing").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        HStack(spacing: 14) {
                            ArtworkView(address: current.artwork, radius: 10).frame(width: 60, height: 60)
                            TrackText(player: current, titleFont: .headline, detailFont: .subheadline)
                            Spacer(minLength: 8)
                            PlayingBars(paused: !current.playing)
                        }
                        .padding(12)
                        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 18, style: .continuous))
                        .padding(.bottom, 14)
                    }
                    Text(music.spotifyPlays(on: player) ? "Next from Spotify" : "Next").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    UpNextRows(player: player)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .navigationTitle("Up next")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(role: .close, action: onClose) } }
            .containerBackground(.clear, for: .navigation)
        }
    }
}
