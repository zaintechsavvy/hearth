import SwiftUI

/// A camera on the dashboard: live or the latest still, with only its name and state on it. It starts streaming the first
/// time it rests on screen with the dashboard still, and stays live while Home is showing in the foreground and a wall
/// tablet is awake, showing a fresh still while live comes back, and a camera kept on stills keeps to its stills until tapped. One taking a still
/// when the screen wakes takes it as Home appears, the app comes back to the front and a wall tablet wakes from resting.
/// A tap plays a camera on stills live in the tile for two minutes, until its stop button or until it scrolls away, and
/// opens any other camera full screen; its sheet, with saving a snapshot and full screen, opens on a long press.
struct CameraTile: View {
    let tile: Tile
    let source: CameraSource?
    let device: Device?

    var body: some View {
        if let source {
            CameraTileFeed(tile: tile, source: source)
        } else if HomeKitCameras.id(tile.link) != nil {
            HomeKitAwayTile(tile: tile)
        } else {
            PlaceholderTile(tile: tile, device: device)
        }
    }
}

private struct CameraTileFeed: View {
    let tile: Tile
    let source: CameraSource
    @Environment(HomeStore.self) private var store

    var body: some View {
        CameraTileContent(tile: tile, feed: CameraFeed(source: source, backend: store.backend, stills: stills))
            .id("\(String(describing: source))|\(String(describing: stills))")
    }

    private var stills: CameraFeed.Stills? {
        guard tile.options.text("video") == "snapshots" else { return nil }
        return tile.options.number("every").map { .every($0) } ?? .onWake
    }
}

private struct CameraTileContent: View {
    let tile: Tile
    @State var feed: CameraFeed
    @State private var fullScreen = false
    @State private var started = false
    @State private var visible = false
    @Environment(\.scenePhase) private var phase
    @Namespace private var zoom
    @Environment(\.openTile) private var open
    @Environment(WallController.self) private var wall: WallController?
    @Environment(\.scrollLock) private var scroll
    @Environment(HomeStore.self) private var store

    var body: some View {
        CameraPicture(feed: feed, onTile: true)
            .overlay(alignment: .bottomLeading) { CameraChip(feed: feed).padding(10) }
            .overlay(alignment: .center) {
                if feed.stills != nil, !feed.watching, feed.status == .picture {
                    Label("Live", systemImage: "play.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .modifier(CaptionGlass())
                        .allowsHitTesting(false)
                }
            }
            .matchedTransitionSource(id: CameraFullScreen.zoomID, in: zoom)
            .tileSurface(.rest)
            .tileGesture(onTap: tap, onHold: { open(tile.id) })
            .overlay(alignment: .topTrailing) {
                if feed.stills != nil, feed.watching {
                    CameraButton(label: "Back to snapshots", symbol: "stop.fill") { feed.settle() }.padding(10)
                }
            }
            .onScrollVisibilityChange(threshold: 0.2) { shown in
                visible = shown
                if !shown, !fullScreen { feed.settle() }
            }
            .task(id: !started && visible && scroll?.scrolling != true) {
                guard !started, visible, scroll?.scrolling != true else { return }
                try? await Task.sleep(for: .milliseconds(400))
                if !Task.isCancelled { started = true }
            }
            .task(id: "\(feed.attempt)|\(running)") {
                if running { await feed.run() }
            }
            .task { await feed.prepare() }
            .onAppear { feed.refresh() }
            .task(id: uploading) {
                guard uploading else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled { HomeKitSnapshotUpload.send(feed, as: tile.link, to: store.backend) }
                }
            }
            .onChange(of: phase) { _, phase in
                if phase == .active { feed.refresh() }
                if phase == .background, visible { HomeKitSnapshotUpload.send(feed, as: tile.link, to: store.backend, now: true) }
            }
            .onChange(of: wall?.resting) { _, resting in if resting == false { feed.refresh() } }
            .fullScreenCover(isPresented: $fullScreen) { CameraFullScreen(feed: feed).navigationTransition(.zoom(sourceID: CameraFullScreen.zoomID, in: zoom)) }
            .onChange(of: feed.restore) { _, restore in
                guard restore else { return }
                feed.restore = false
                fullScreen = true
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(feed.source.name)
            .accessibilityAction(named: "Show full screen") {
                feed.watch()
                fullScreen = true
            }
    }

    private var uploading: Bool { feed.homeKit != nil && visible && phase == .active && wall?.resting != true }

    private var running: Bool { (started && phase != .background && wall?.resting != true) || fullScreen || feed.pictureInPicture }

    private func tap() {
        Haptics.tap()
        if feed.stills != nil, !feed.watching { feed.watch() } else { fullScreen = true }
    }
}

/// What saving a snapshot came to, shown briefly over the picture.
struct CameraNotice: Equatable {
    var id = UUID()
    var text: String
    var failed: Bool

    @MainActor static func saving(_ feed: CameraFeed) async -> CameraNotice {
        do {
            try await feed.saveSnapshot()
            Haptics.success()
            return CameraNotice(text: "Saved to Photos", failed: false)
        } catch {
            Haptics.error()
            return CameraNotice(text: error.localizedDescription, failed: true)
        }
    }
}

struct CameraNoticeView: View {
    let notice: CameraNotice?
    @State private var shown: CameraNotice?

    var body: some View {
        Group {
            if let shown {
                Label(shown.text, systemImage: shown.failed ? "exclamationmark.triangle" : "checkmark.circle.fill")
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 30)
                    .glassEffect(.regular, in: .capsule)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(Tiles.spring, value: shown)
        .task(id: notice) {
            shown = notice
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { shown = nil }
        }
    }
}
