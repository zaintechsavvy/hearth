import AVFoundation
import HomeKit
import SwiftUI

/// The feed's picture: the live video once it plays, the latest still under it, and what to do when neither arrives.
struct CameraPicture: View {
    let feed: CameraFeed
    var fill = true
    /// The view whose player layer Picture in Picture follows.
    var offersPictureInPicture = false
    @State private var shown = false

    var body: some View {
        Color(white: 0.09).overlay {
            if let still = feed.still {
                Image(uiImage: still)
                    .resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
                    .accessibilityLabel("Latest picture from \(feed.source.name)")
            }
        }
        .clipped()
        .overlay {
            if let camera = feed.homeKit, camera.sample == nil {
                ZStack {
                    HomeKitPicture(feed: feed, source: camera.snapshot, current: feed.status != .live)
                    HomeKitPicture(feed: feed, source: shown ? camera.stream : nil, current: feed.status == .live)
                        .opacity(feed.status == .live ? 1 : 0)
                        .accessibilityLabel("Live view from \(feed.source.name)")
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Picture from \(feed.source.name)")
                .onAppear { shown = true }
                .onDisappear { shown = false }
            }
        }
        .overlay {
            if feed.player != nil {
                CameraVideo(feed: feed, gravity: fill ? .resizeAspectFill : .resizeAspect, offersPictureInPicture: offersPictureInPicture)
                    .opacity(feed.status == .live ? 1 : 0)
                    .accessibilityLabel("Live view from \(feed.source.name)")
            }
        }
        .overlay {
            if feed.status == .offline {
                VStack(spacing: 12) {
                    Image(systemName: "video.slash").font(.title2)
                    Text("Cannot reach this camera").font(.subheadline)
                    Button("Try again", systemImage: "arrow.clockwise") { feed.retry() }
                        .font(.subheadline.weight(.medium))
                        .buttonStyle(.glass)
                }
                .foregroundStyle(Color(white: 0.85))
                .environment(\.colorScheme, .dark)
            } else if feed.status == .connecting, feed.still == nil {
                ProgressView().tint(.white)
            }
        }
        .clipped()
        .animation(.smooth, value: feed.status)
    }
}

/// The camera's name and how it is showing, as the web tile's caption: a breathing green dot while live.
struct CameraChip: View {
    let feed: CameraFeed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(dot)
                .frame(width: 8, height: 8)
                .phaseAnimator([1, 0.45]) { $0.opacity(feed.status == .live && !reduceMotion ? $1 : 1) } animation: { _ in .easeInOut(duration: 1.2) }
            Text(feed.source.name).fontWeight(.medium).lineLimit(1)
            Text(badge).foregroundStyle(.secondary).lineLimit(1).fixedSize().contentTransition(.opacity)
        }
        .animation(.smooth, value: feed.status)
        .font(.footnote)
        .padding(.horizontal, 11)
        .frame(height: 30)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
    }

    private var dot: Color {
        switch feed.status {
        case .live: .green
        case .picture: .orange
        case .offline: .red
        case .connecting: .gray
        }
    }

    private var badge: String {
        switch feed.status {
        case .connecting: "Connecting"
        case .live: "Live"
        case .picture:
            if feed.isDemo { "Sample" } else if case .every(let every) = feed.stills { every < 60 ? "Every \(Int(every)) s" : "Every \(Int((every / 60).rounded())) min" } else { "Last picture" }
        case .offline: "No video"
        }
    }
}

/// A round glass button over the picture.
struct CameraButton: View {
    let label: String
    let symbol: String
    var size: CGFloat = 34
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .medium))
                .frame(width: size, height: size)
                .contentShape(.circle)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct CameraVideo: UIViewRepresentable {
    let feed: CameraFeed
    let gravity: AVLayerVideoGravity
    let offersPictureInPicture: Bool

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        view.playerLayer.videoGravity = gravity
        if view.playerLayer.player !== feed.player { view.playerLayer.player = feed.player }
        if offersPictureInPicture, feed.player != nil { feed.offerPictureInPicture(from: view.playerLayer) }
    }
}

/// HomeKit's own view of a camera's snapshot or stream, the only way HomeKit shows either.
private struct HomeKitPicture: UIViewRepresentable {
    let feed: CameraFeed
    let source: HMCameraSource?
    let current: Bool

    func makeUIView(context: Context) -> HMCameraView {
        let view = HMCameraView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        DisplayHolds.track(view)
        return view
    }

    func updateUIView(_ view: HMCameraView, context: Context) {
        if view.cameraSource !== source { view.cameraSource = source }
        if current { feed.homeKitView = view }
    }
}
