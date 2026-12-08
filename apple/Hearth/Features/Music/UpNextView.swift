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
                VStack(spacing: compact ? 2 : 4) {
                    ForEach(Array(queue.prefix(limit).enumerated()), id: \.offset) { index, track in
                        Button { skip(index) } label: {
                            HStack(spacing: compact ? 10 : 12) {
                                ArtworkView(address: track.artwork, radius: 6).frame(width: compact ? 34 : 44, height: compact ? 34 : 44)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(track.title).font((compact ? Font.footnote : .body).weight(.medium)).lineLimit(1)
                                    if let artist = track.artist { Text(artist).font(compact ? .caption : .footnote).foregroundStyle(.secondary).lineLimit(1) }
                                }
                                Spacer(minLength: 0)
                                if !compact, let duration = track.duration { Text(Clock.string(duration)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary) }
                            }
                            .padding(.vertical, compact ? 2 : 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(skipping || !current.can.next)
                        .accessibilityLabel("Play \(track.title)\(track.artist.map { " by \($0)" } ?? "")")
                    }
                }
            } else {
                Text(music.queue == nil ? "Asking what plays next…" : current.title == nil ? "Play something to see what follows." : "Nothing is queued after this.")
                    .font(compact ? .footnote : .subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: current.media?.id) { await music.loadQueue(for: player) }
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
    @Environment(MusicStore.self) private var music
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let current = music.live(player)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if current.title != nil {
                        Text("Now playing").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            ArtworkView(address: current.artwork, radius: 8).frame(width: 54, height: 54)
                            TrackText(player: current, titleFont: .body.weight(.semibold), detailFont: .subheadline)
                            Spacer(minLength: 0)
                            Image(systemName: "waveform").symbolEffect(.variableColor.iterative, isActive: current.playing).foregroundStyle(.secondary)
                        }
                    }
                    Text(music.spotifyPlays(on: player) ? "Next from Spotify" : "Next").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 8)
                    UpNextRows(player: player)
                }
                .padding(20)
            }
            .navigationTitle("Up next")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
        }
    }
}
