import SwiftUI

/// The end of the dashboard's summary line: on iPad what plays in the home, which opens the player (an iPhone keeps it in
/// the tab bar's accessory), and a quiet note while live updates reconnect.
struct HeaderStatus: View {
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @Environment(MusicStore.self) private var music: MusicStore?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var playing: String?
    @ScaledMetric(relativeTo: .subheadline) private var artwork: CGFloat = 26
    @Namespace private var zoom

    var body: some View {
        HStack(spacing: 12) {
            if sizeClass == .regular, let player = music?.nowPlaying, let title = player.title {
                Button { playing = player.id } label: {
                    HStack(spacing: 8) {
                        ArtworkView(address: player.artwork, radius: artwork / 2).frame(width: artwork, height: artwork).clipShape(.circle)
                        Text(player.artist.map { "\(title) – \($0)" } ?? title).font(.subheadline).lineLimit(1)
                    }
                    .padding(3)
                    .padding(.trailing, 9)
                    .background(Capsule().fill(.primary.opacity(0.08)))
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .matchedTransitionSource(id: "now-playing", in: zoom)
                .accessibilityLabel("Now playing \(title). Open the player")
                .transition(.opacity)
            }
            if !wall.settings.enabled && !store.live { LiveMarker().fixedSize().transition(.opacity) }
        }
        .animation(Motion.fade, value: store.live)
        .animation(Motion.gentle, value: music?.nowPlaying?.title)
        .fullScreenCover(isPresented: Binding(get: { playing != nil }, set: { if !$0 { playing = nil } })) {
            if let music, let playing {
                PlayerView(playerId: playing).environment(store).environment(music).navigationTransition(.zoom(sourceID: "now-playing", in: zoom))
            }
        }
    }
}

/// Shown only while the live stream is down, since live is the normal state and needs no badge.
private struct LiveMarker: View {
    var body: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.mini)
            Text("Connecting").font(.caption)
        }
        .foregroundStyle(.secondary)
        .accessibilityLabel("Connecting to live updates")
    }
}
