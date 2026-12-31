import SwiftUI

/// A camera filling the screen in either orientation, keeping the feed it was opened from so live video does not
/// reconnect, and live for as long as it shows, even for a camera kept on stills. A tap hides the controls; starting Picture in Picture closes it, and stopping one brings it back. Closing it
/// otherwise turns the sound off, as the tile it returns to has no way to.
struct CameraFullScreen: View {
    static let zoomID = "camera"

    let feed: CameraFeed
    @Environment(\.dismiss) private var dismiss
    @State private var chrome = true
    @State private var fill = false
    @State private var notice: CameraNotice?
    @State private var events: CameraEventList?
    @State private var showingEvents = false

    var body: some View {
        CameraPicture(feed: feed, fill: fill, offersPictureInPicture: true)
            .ignoresSafeArea()
            .contentShape(.rect)
            .onTapGesture(count: 2) { withAnimation(.smooth) { fill.toggle() } }
            .onTapGesture { withAnimation(.smooth) { chrome.toggle() } }
            .gesture(MagnifyGesture().onEnded { value in
                withAnimation(.smooth) { fill = value.magnification > 1 }
            })
            .accessibilityAction(named: fill ? "Fit to screen" : "Fill screen") { fill.toggle() }
            .overlay(alignment: .top) {
                HStack {
                    CameraChip(feed: feed, full: true)
                    Spacer()
                    CameraButton(label: "Close", symbol: "xmark", size: 44) { dismiss() }
                }
                .overlay(alignment: .top) { CameraNoticeView(notice: notice).padding(.top, 52) }
                .padding()
                .opacity(chrome ? 1 : 0)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 14) {
                    if feed.canListen {
                        CameraButton(label: feed.listening ? "Mute" : "Listen", symbol: feed.listening ? "speaker.wave.2.fill" : "speaker.slash", size: 50, on: feed.listening) { feed.listening.toggle() }
                    }
                    if feed.canTalk {
                        CameraButton(label: feed.talking ? "Stop talking" : "Talk", symbol: feed.talking ? "mic.fill" : "mic.slash", size: 50, on: feed.talking) {
                            Task {
                                do { try await feed.toggleTalking() } catch { notice = CameraNotice(text: error.localizedDescription, failed: true) }
                            }
                        }
                    }
                    if feed.liveUnavailable {
                        CameraButton(label: "Try live again", symbol: "arrow.clockwise", size: 50) { feed.retry() }
                    }
                    if feed.pictureInPicturePossible {
                        CameraButton(label: "Picture in Picture", symbol: "pip.enter", size: 50) { feed.togglePictureInPicture() }
                    }
                    if feed.status != .offline, feed.homeKit == nil {
                        CameraButton(label: "Save a snapshot", symbol: "square.and.arrow.down", size: 50) {
                            Task { notice = await CameraNotice.saving(feed) }
                        }
                    }
                    if events?.available == true {
                        CameraButton(label: "Events", symbol: "list.bullet.rectangle", size: 50) { showingEvents = true }
                    }
                }
                .padding(.bottom, 24)
                .opacity(chrome ? 1 : 0)
            }
            .environment(\.colorScheme, .dark)
            .background(Color.black)
            .statusBarHidden(!chrome)
            .persistentSystemOverlays(chrome ? .automatic : .hidden)
            .onChange(of: feed.pictureInPicture) { _, active in if active { dismiss() } }
            .onAppear { feed.hold(true) }
            .onDisappear {
                feed.hold(false)
                if !feed.pictureInPicture { feed.listening = false }
            }
            .task {
                guard case .device(let id) = feed.source.origin, let client = feed.client else { return }
                let list = CameraEventList(deviceId: id, client: client)
                await list.load()
                events = list
            }
            .sheet(isPresented: $showingEvents) {
                if let events {
                    CameraEventsSheet(list: events)
                        .presentationDetents([.medium, .large])
                        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                }
            }
    }
}

/// A camera tile's sheet: the camera large, and what can be done with it.
struct CameraPanel: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store

    var body: some View {
        if let snapshot = store.snapshot, let source = CameraSource(tile: tile.link, label: tile.label, in: snapshot) {
            CameraPanelContent(feed: CameraFeed(source: source, backend: store.backend)).id(source)
        } else if HomeKitCameras.id(tile.link) != nil {
            HomeKitCameraChooser(tile: tile)
        } else {
            ContentUnavailableView("This camera is no longer connected", systemImage: "video.slash")
        }
    }
}

private struct CameraPanelContent: View {
    @State var feed: CameraFeed
    @State private var fullScreen = false
    @State private var notice: CameraNotice?
    @Namespace private var zoom

    var body: some View {
        VStack(spacing: 18) {
            CameraPicture(feed: feed, offersPictureInPicture: true)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(alignment: .bottomLeading) { CameraChip(feed: feed).padding(10) }
                .overlay(alignment: .top) { CameraNoticeView(notice: notice).padding(10) }
                .clipShape(.rect(cornerRadius: Tiles.radius, style: .continuous))
                .matchedTransitionSource(id: CameraFullScreen.zoomID, in: zoom)
                .onTapGesture { fullScreen = true }
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button("Full screen", systemImage: "arrow.up.left.and.arrow.down.right") { fullScreen = true }
                    if feed.pictureInPicturePossible {
                        Button("Picture in Picture", systemImage: "pip.enter") { feed.togglePictureInPicture() }
                    }
                    if feed.status != .offline, feed.homeKit == nil {
                        Button("Save snapshot", systemImage: "square.and.arrow.down") { Task { notice = await CameraNotice.saving(feed) } }
                    }
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .font(.subheadline.weight(.medium))
            }
        }
        .padding(.top, 8)
        .task(id: feed.attempt) { await feed.run() }
        .fullScreenCover(isPresented: $fullScreen) { CameraFullScreen(feed: feed).navigationTransition(.zoom(sourceID: CameraFullScreen.zoomID, in: zoom)) }
        .onChange(of: feed.restore) { _, restore in
            guard restore else { return }
            feed.restore = false
            fullScreen = true
        }
    }
}
