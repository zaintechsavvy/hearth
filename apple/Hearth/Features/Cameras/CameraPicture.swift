import AVFoundation
import HomeKit
import SwiftUI

/// The feed's picture: the live video once it plays, the latest still under it, and what to do when neither arrives. On
/// a tile, a camera with no picture yet, or none at all, is a camera symbol on the tile's own surface.
struct CameraPicture: View {
    let feed: CameraFeed
    var fill = true
    var onTile = false
    /// The view whose player layer Picture in Picture follows.
    var offersPictureInPicture = false
    @State private var shown = false

    private var blank: Bool { onTile && feed.still == nil && feed.status != .live && feed.homeKit?.snapshot == nil }

    var body: some View {
        (blank ? Color.clear : Color(white: 0.09)).overlay {
            if let still = feed.still {
                Image(uiImage: still)
                    .resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
                    .modifier(DemoDrift(active: feed.isDemo && feed.status == .live))
                    .accessibilityLabel("Latest picture from \(feed.source.name)")
            }
        }
        .clipped()
        .overlay {
            if let camera = feed.homeKit, camera.sample == nil {
                ZStack {
                    HomeKitPicture(feed: feed, source: camera.snapshot, current: feed.status != .live, fill: fill)
                        .opacity(feed.frozen ? 0 : 1)
                    HomeKitPicture(feed: feed, source: shown ? camera.stream : nil, current: feed.status == .live, fill: fill)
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
            if blank {
                Image(systemName: feed.status == .offline ? "video.slash" : "video")
                    .font(.system(size: 30))
                    .foregroundStyle(.secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityLabel(feed.status == .offline ? "Cannot reach this camera" : "No picture yet")
            } else if feed.status == .offline {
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

/// A demo camera's still, live full screen, creeps slowly in and across as a fixed camera's view stirs, so it reads as video.
private struct DemoDrift: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active, !reduceMotion {
            content.phaseAnimator([false, true]) { view, far in
                view.scaleEffect(far ? 1.09 : 1.04).offset(x: far ? -10 : 6, y: far ? -4 : 2)
            } animation: { _ in .easeInOut(duration: 16) }
            .clipped()
        } else {
            content
        }
    }
}

/// The camera's name and a short status: a breathing green dot while live and a red one offline. Full screen, on darker glass, it also says
/// LIVE, Offline, or how old the picture is, ticking each second in a fixed width so the capsule never jumps; a tile keeps
/// to the name and the dot, adding only Offline, so the cameras stay quiet beside the controls.
struct CameraChip: View {
    let feed: CameraFeed
    var full = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: full ? 8 : 6) {
            if let dot {
                Image(systemName: "circle.fill")
                    .font(.system(size: 7))
                    .foregroundStyle(dot)
                    .symbolEffect(.pulse, options: .repeat(.continuous), isActive: feed.status == .live && !reduceMotion)
                    .transition(.scale.combined(with: .opacity))
            }
            Text(feed.source.name).fontWeight(.medium).lineLimit(1)
            if full || feed.status == .offline { status.foregroundStyle(full ? AnyShapeStyle(.white.opacity(0.75)) : AnyShapeStyle(.secondary)).lineLimit(1).fixedSize() }
        }
        .animation(.smooth, value: feed.status)
        .font(full ? .subheadline : .caption)
        .foregroundStyle(full ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, full ? 12 : 9)
        .frame(height: full ? 32 : 24)
        .modifier(CaptionGlass(dark: full))
        .accessibilityElement(children: .combine)
    }

    private var dot: Color? {
        switch feed.status {
        case .live: .green
        case .offline: .red
        case .picture, .connecting: nil
        }
    }

    @ViewBuilder private var status: some View {
        switch feed.status {
        case .live: Text("LIVE").font(.caption.weight(.semibold)).tracking(0.6).foregroundStyle(.white)
        case .offline: Text("Offline")
        case .picture, .connecting:
            if let date = feed.pictureDate {
                TimelineView(.periodic(from: date, by: 1)) { context in
                    ZStack(alignment: .trailing) {
                        Text(full ? "00m ago" : "00m").hidden()
                        Text(Self.age(context.date.timeIntervalSince(date)) + (full ? " ago" : ""))
                    }
                    .monospacedDigit()
                    .accessibilityLabel("Picture from \(date.formatted(.relative(presentation: .numeric)))")
                }
            }
        }
    }

    private static func age(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return s < 1 ? "Now" : s < 60 ? "\(s)s" : s < 3600 ? "\(s / 60)m" : s < 86_400 ? "\(s / 3600)h" : "\(s / 86_400)d"
    }
}

/// A capsule of glass behind a caption on the picture. Liquid Glass reshapes itself under the editing wobble's rotation,
/// so while tiles are being arranged the capsule is frosted instead and holds its shape. `dark` tints it so white text
/// reads over a bright picture full screen.
struct CaptionGlass: ViewModifier {
    var dark = false
    @Environment(\.tilesEditing) private var editing

    func body(content: Content) -> some View {
        if editing {
            content.background(.thinMaterial, in: .capsule)
        } else {
            content.glassEffect(dark ? .regular.tint(.black.opacity(0.5)) : .regular, in: .capsule)
        }
    }
}

/// A round glass button over the picture.
struct CameraButton: View {
    let label: String
    let symbol: String
    var size: CGFloat = 34
    /// Set while what the button toggles is on, which fills it.
    var on = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .medium))
                .frame(width: size, height: size)
                .foregroundStyle(on ? Color.black : Color.primary)
                .background(Circle().fill(on ? Color.white : Color.clear))
                .glassEffect(.regular.interactive(), in: .circle)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .contentShape(.rect)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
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

/// HomeKit's own view of a camera's snapshot or stream.
private struct HomeKitPicture: UIViewRepresentable {
    let feed: CameraFeed
    let source: HMCameraSource?
    let current: Bool
    let fill: Bool

    func makeUIView(context: Context) -> HomeKitCameraHost {
        let host = HomeKitCameraHost()
        DisplayHolds.track(host.camera)
        return host
    }

    func updateUIView(_ host: HomeKitCameraHost, context: Context) {
        host.fill = fill
        host.source = source
        if current { feed.homeKitView = host.camera }
    }
}

/// Clips an `HMCameraView` it frames itself, centred at the source's aspect ratio, and hands it a snapshot only once it
/// has a size, again on the next turn and whenever the size changes, as `HMCameraView` otherwise lays a snapshot out at its
/// native size in the top-left corner.
private final class HomeKitCameraHost: UIView {
    let camera = HMCameraView()
    private var laidOut: CGSize = .zero

    var fill = true {
        didSet { if fill != oldValue { setNeedsLayout() } }
    }

    var source: HMCameraSource? {
        didSet {
            guard source !== oldValue else { return }
            setNeedsLayout()
            show()
        }
    }

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        clipsToBounds = true
        camera.isUserInteractionEnabled = false
        camera.backgroundColor = .clear
        camera.contentMode = .scaleAspectFill
        addSubview(camera)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        place()
        if bounds.size != laidOut { show() }
    }

    private var cameraFrame: CGRect {
        let ratio = source.map { CGFloat($0.aspectRatio) }.flatMap { $0 > 0 && $0.isFinite ? $0 : nil } ?? 16 / 9
        let fillsWidth = (bounds.width / bounds.height > ratio) == fill
        let size = fillsWidth
            ? CGSize(width: bounds.width, height: bounds.width / ratio)
            : CGSize(width: bounds.height * ratio, height: bounds.height)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }

    private func place() {
        guard !bounds.isEmpty else { return }
        let frame = cameraFrame
        if camera.frame != frame { camera.frame = frame }
        guard camera.cameraSource is HMCameraSnapshot else { return }
        camera.layoutIfNeeded()
        for view in camera.subviews where view.frame != camera.bounds {
            view.frame = camera.bounds
        }
        fillContents(of: camera)
    }

    private func fillContents(of view: UIView) {
        view.contentMode = .scaleAspectFill
        view.layer.sublayers?.forEach { if $0.contents != nil { $0.contentsGravity = .resizeAspectFill } }
        view.subviews.forEach(fillContents)
    }

    private func show() {
        guard let source else { return camera.cameraSource = nil }
        guard !bounds.isEmpty else { return }
        let resized = bounds.size != laidOut
        laidOut = bounds.size
        let snapshot = source is HMCameraSnapshot
        guard camera.cameraSource !== source || (resized && snapshot) else { return }
        assign(source)
        guard snapshot else { return }
        let shown = ObjectIdentifier(source)
        DispatchQueue.main.async { [weak self] in
            guard let self, let source = self.source, ObjectIdentifier(source) == shown, self.camera.cameraSource === source else { return }
            self.assign(source)
        }
    }

    private func assign(_ source: HMCameraSource) {
        place()
        camera.cameraSource = nil
        camera.cameraSource = source
        camera.setNeedsLayout()
        camera.layoutIfNeeded()
        place()
    }
}
