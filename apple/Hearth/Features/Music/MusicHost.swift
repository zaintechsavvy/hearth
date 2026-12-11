import SwiftUI

/// Owns the home's `MusicStore` for the tabs, reads Spotify while the app is open, and on an iPhone's Home tab keeps what plays in
/// the tab bar's accessory, which opens the full player.
///
/// The app controls speakers elsewhere in the home and plays no audio itself, so iOS would not show it in Control
/// Centre or on the Lock Screen: `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter` are left to the apps that play.
struct MusicHost: ViewModifier {
    @State private var music: MusicStore
    @State private var shownId: String?
    @State private var openId: String?
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Namespace private var zoom

    let onScreen: Bool

    init(home: HomeStore, onScreen: Bool) {
        _music = State(initialValue: MusicStore(home: home))
        self.onScreen = onScreen
    }

    /// What plays now, or what played last while it is paused, so pausing from the bar keeps it there.
    private var shown: Player? {
        if let playing = music.nowPlaying { return playing }
        guard case .mediaPlayer(let player)? = music.home.snapshot?.device(shownId) else { return nil }
        let live = music.shown(player)
        return live.title != nil && live.state == "paused" ? live : nil
    }

    func body(content: Content) -> some View {
        let player = shown
        content
            .accessory(enabled: onScreen && sizeClass == .compact && player != nil) {
                NowPlayingAccessory(player: player) { openId = player?.id }
                    .matchedTransitionSource(id: "now-playing", in: zoom)
            }
            .fullScreenCover(isPresented: Binding(get: { openId != nil }, set: { if !$0 { openId = nil } })) {
                if let openId {
                    PlayerView(playerId: openId)
                        .environment(music.home)
                        .environment(music)
                        .navigationTransition(.zoom(sourceID: "now-playing", in: zoom))
                }
            }
            .onChange(of: music.nowPlaying?.id, initial: true) { _, id in if let id { shownId = id } }
            .environment(music)
            .task(id: phase == .active) {
                guard phase == .active else { return }
                await music.run()
            }
    }
}

private extension View {
    @ViewBuilder func accessory(enabled: Bool, @ViewBuilder content: () -> some View) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: enabled, content: content)
        } else {
            tabViewBottomAccessory(content: content)
        }
    }
}

/// The mini player in the tab bar: the cover, what plays, play or pause, and next. A tap opens the full player. The cover is a
/// circle, so its curve follows the pill's ends.
private struct NowPlayingAccessory: View {
    let player: Player?
    let onOpen: () -> Void
    @Environment(MusicStore.self) private var music
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @State private var plays = 0
    @State private var skips = 0

    var body: some View {
        let inline = placement == .inline
        HStack(spacing: 12) {
            ArtworkView(address: player?.artwork, radius: inline ? 13 : 15).frame(width: inline ? 26 : 30, height: inline ? 26 : 30)
            if let player {
                VStack(alignment: .leading, spacing: 1) {
                    Text(player.title ?? "Nothing playing").font(.subheadline.weight(.semibold)).lineLimit(1)
                    if !inline, let artist = player.artist { Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Button {
                    plays += 1
                    music.act(player, player.playing ? .pause : .play)
                } label: {
                    Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.system(size: 17)).contentTransition(.symbolEffect(.replace)).frame(width: 36, height: 36)
                }
                .accessibilityLabel(player.playing ? "Pause" : "Play")
                if !inline, player.can.next {
                    Button {
                        skips += 1
                        music.act(player, .next)
                    } label: {
                        Image(systemName: "forward.fill").font(.system(size: 17)).symbolEffect(.bounce.down, options: .speed(1.5), value: skips).frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Next")
                }
            } else {
                Text("Nothing playing").font(.subheadline).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, inline ? 8 : 12)
        .padding(.trailing, 12)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .feedback(trigger: [plays, skips])
        .onTapGesture { if player != nil { onOpen() } }
        .accessibilityAction(named: "Open the player") { onOpen() }
    }
}

extension View {
    func music(_ home: HomeStore, shown: Bool) -> some View { modifier(MusicHost(home: home, onScreen: shown)) }
}
