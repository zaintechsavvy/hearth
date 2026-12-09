import SwiftUI

/// The end of the dashboard's summary line, as on the web: what plays in the home, which opens the player, and
/// whether changes made elsewhere arrive as they happen.
struct HeaderStatus: View {
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @Environment(MusicStore.self) private var music: MusicStore?
    @State private var playing: String?

    var body: some View {
        HStack(spacing: 12) {
            if let player = music?.nowPlaying, let title = player.title {
                Button { playing = player.id } label: {
                    HStack(spacing: 8) {
                        ArtworkView(address: player.artwork, radius: 13).frame(width: 26, height: 26).clipShape(.circle)
                        Text(player.artist.map { "\(title) – \($0)" } ?? title).font(.subheadline).lineLimit(1)
                    }
                    .padding(3)
                    .padding(.trailing, 9)
                    .background(Capsule().fill(Color.gray.opacity(0.12)))
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Now playing \(title). Open the player")
                .transition(.opacity)
            }
            if !wall.settings.enabled { LiveMarker(live: store.live).fixedSize() }
        }
        .animation(.smooth(duration: 0.3), value: music?.nowPlaying?.title)
        .fullScreenCover(isPresented: Binding(get: { playing != nil }, set: { if !$0 { playing = nil } })) {
            if let music, let playing {
                PlayerView(playerId: playing).environment(store).environment(music)
            }
        }
    }
}

private struct LiveMarker: View {
    let live: Bool
    @State private var dim = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(live ? Color.green : Color.secondary)
                .frame(width: 6, height: 6)
                .opacity(live && dim ? 0.35 : 1)
                .animation(live ? .easeInOut(duration: 1.2).repeatForever(autoreverses: true) : .default, value: dim)
            Text(live ? "Live" : "Connecting").font(.caption)
        }
        .foregroundStyle(.secondary)
        .onAppear { dim = true }
        .accessibilityLabel(live ? "Live. Updates arrive as they happen" : "Connecting to live updates")
    }
}
