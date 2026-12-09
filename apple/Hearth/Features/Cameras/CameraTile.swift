import SwiftUI

/// A camera on the dashboard: live or the latest still, with its name and state. A tap opens it full screen, or plays a
/// camera kept on stills live for two minutes; press and hold opens its sheet.
struct CameraTile: View {
    let tile: Tile
    let snapshot: HomeSnapshot

    var body: some View {
        if let source = CameraSource(link: tile.link, in: snapshot) {
            CameraTileFeed(tile: tile, source: source)
        } else if HomeKitCameras.id(tile.link) != nil {
            HomeKitAwayTile(tile: tile)
        } else {
            PlaceholderTile(tile: tile, device: snapshot.device(tile.link))
        }
    }
}

private struct CameraTileFeed: View {
    let tile: Tile
    let source: CameraSource
    @Environment(HomeStore.self) private var store

    var body: some View {
        CameraTileContent(tile: tile, feed: CameraFeed(source: source, backend: store.backend, every: tile.options.text("video") == "snapshots" ? tile.options.number("every") ?? 30 : nil))
            .id(source)
    }
}

private struct CameraTileContent: View {
    let tile: Tile
    @State var feed: CameraFeed
    @State private var fullScreen = false
    @State private var width: CGFloat = 0
    @State private var notice: CameraNotice?
    @Namespace private var zoom
    @Environment(\.openTile) private var open

    var body: some View {
        CameraPicture(feed: feed)
            .overlay(alignment: .bottomLeading) { CameraChip(feed: feed).padding(10) }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 8) {
                    if width > 300, feed.status != .offline {
                        CameraButton(label: "Save a snapshot from \(feed.source.name)", symbol: "square.and.arrow.down") { save() }
                    }
                    CameraButton(label: "Show \(feed.source.name) full screen", symbol: "arrow.up.left.and.arrow.down.right") { fullScreen = true }
                }
                .padding(10)
            }
            .overlay(alignment: .center) {
                if feed.every != nil, !feed.watching, feed.status == .picture {
                    Label("Live", systemImage: "play.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .glassEffect(.regular, in: .capsule)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) { CameraNoticeView(notice: notice).padding(10) }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .matchedTransitionSource(id: CameraFullScreen.zoomID, in: zoom)
            .tileSurface(.rest)
            .tileGesture(onTap: tap, onHold: { open(tile.id) })
            .task(id: feed.attempt) { await feed.run() }
            .fullScreenCover(isPresented: $fullScreen) { CameraFullScreen(feed: feed).navigationTransition(.zoom(sourceID: CameraFullScreen.zoomID, in: zoom)) }
            .onChange(of: feed.restore) { _, restore in
                guard restore else { return }
                feed.restore = false
                fullScreen = true
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(feed.source.name)
    }

    private func tap() {
        Haptics.tap()
        if feed.every != nil, !feed.watching { feed.watch() } else { fullScreen = true }
    }

    private func save() {
        Task { notice = await CameraNotice.saving(feed) }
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
        .animation(.smooth, value: shown)
        .task(id: notice) {
            shown = notice
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { shown = nil }
        }
    }
}
