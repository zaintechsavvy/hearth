import AVFoundation
import AVKit
import CoreImage
import HomeKit
import Observation
import OSLog
import Photos
import UIKit

/// One camera's picture, as `integration-camera-tile.tsx` plays it: live HLS relayed through Hearth once a frame has
/// actually played, or for an integration's camera without HLS, the MJPEG Home Assistant makes of it once it moves.
/// When neither plays it shows a fresh still every 10 seconds, says live is unavailable, and tries live again after
/// 10 s, 30 s, then every two minutes. On `stills`, it shows a still taken on a timer or each time `refresh()` is called
/// instead, and plays live for two minutes after `watch()` and for as long as the full screen view holds it. An Apple
/// Home camera streams through HomeKit the same way, shown by `HMCameraView` rather than a player.
@MainActor
@Observable
final class CameraFeed {
    enum Status: Equatable {
        case connecting, live, picture, offline
    }

    enum Stills: Equatable {
        case onWake
        case every(Double)
    }

    private struct Failure: LocalizedError {
        var errorDescription: String?
    }

    private static let firstFrame: Duration = .seconds(45)
    private static let still: TimeInterval = 10
    private static let reconnects = 3
    private static let pictureEvery: Duration = .seconds(2)
    private static let retryLive: TimeInterval = 120
    private static let retrySoon: [TimeInterval] = [10, 30]
    /// How often stills refresh while live video is not playing.
    private static let fallbackEvery: Duration = .seconds(10)
    private static let mjpegMotion: TimeInterval = 10
    private static let mjpegChanges = 3
    private static let mjpegStill: TimeInterval = 15
    private static let homeKitPatience: Duration = .seconds(30)
    private static let homeKitStillEvery: Duration = .seconds(10)
    nonisolated private static let log = Logger(subsystem: "Hearth", category: "CameraFeed")
    private static let pictureFailures = 3
    private static let watchFor: Duration = .seconds(120)
    private static let frameContext = CIContext()

    /// Set while the wall rests: live video pauses and Apple Home streams stop until it wakes.
    static var resting = false {
        didSet { if resting != oldValue { HomeKitCameras.shared.cameras.forEach { $0.restChanged() } } }
    }
    /// Every feed, so the audio session follows whichever have their sound on rather than the last one to stop.
    private static let feeds = NSHashTable<CameraFeed>.weakObjects()
    private static var audioActive = false

    let source: CameraSource
    let stills: Stills?
    let homeKit: HomeKitCamera?
    private(set) var status: Status = .connecting {
        didSet { if status != .picture { liveUnavailable = false } }
    }
    /// Set while stills stand in for live video that would not play.
    private(set) var liveUnavailable = false
    private(set) var still: UIImage? {
        didSet { stillAt = still == nil ? nil : Date() }
    }
    /// When `still` arrived, which a HomeKit camera's snapshot's own capture date stands in for.
    private(set) var stillAt: Date?
    var pictureDate: Date? { homeKit.flatMap { $0.sample == nil ? $0.snapshot?.captureDate : nil } ?? stillAt }
    private(set) var player: AVPlayer?
    private(set) var watching = false
    /// Set while `still` is the last live frame from stopping, kept until the next scheduled still replaces it.
    private(set) var frozen = false
    private(set) var pictureInPicture = false
    /// Bumped to start over, which the view running `run()` keys its task on.
    private(set) var attempt = 0
    private(set) var retrieving = false
    /// Set when Picture in Picture asks for the full screen view back.
    var restore = false
    /// Plays the camera's sound. It stops with the feed's run, as nothing is left to hear.
    var listening = false {
        didSet {
            guard listening != oldValue else { return }
            if !listening { talking = false }
            Self.updateAudioSession()
            player?.isMuted = !listening
            homeKit?.listening = listening
        }
    }
    /// Talking back, which only an Apple Home camera with a speaker can do; the demo home's cameras pretend to.
    private(set) var talking = false {
        didSet {
            guard talking != oldValue else { return }
            homeKit?.talking = talking
            Self.updateAudioSession()
        }
    }
    /// Set while the live video carries a sound track, which is all a camera Hearth relays can be heard through.
    private(set) var hasSound = false

    @ObservationIgnored private let backend: Backend
    @ObservationIgnored private var pip: AVPictureInPictureController?
    @ObservationIgnored private var pipDelegate: PictureInPictureDelegate?
    @ObservationIgnored private var watchTimer: Task<Void, Never>?
    /// Set while the full screen view shows the feed, which keeps a camera on stills live until it closes.
    @ObservationIgnored private var held = false
    @ObservationIgnored private var frames: AVPlayerItemVideoOutput?
    /// The camera view showing what the feed shows now, which saving draws, as HomeKit hands out no image data.
    @ObservationIgnored weak var homeKitView: HMCameraView?

    init(source: CameraSource, backend: Backend, stills: Stills? = nil) {
        self.source = source
        self.backend = backend
        self.stills = stills
        homeKit = if case .homeKit(let id) = source.origin { HomeKitCameras.shared.camera(id) } else { nil }
        Self.feeds.add(self)
    }

    var isDemo: Bool {
        if let homeKit { return homeKit.sample != nil }
        if case .demo = backend { return true }
        return false
    }

    /// The server this feed's camera is on, or nil for the demo home and Apple Home.
    var client: APIClient? {
        if case .server(let client) = backend, !isDemo, homeKit == nil { client } else { nil }
    }

    var canListen: Bool { isDemo || homeKit.map(\.canListen) ?? hasSound }
    var canTalk: Bool { isDemo || homeKit?.canTalk == true }
    var pictureInPicturePossible: Bool { player != nil && status == .live && AVPictureInPictureController.isPictureInPictureSupported() }

    // MARK: Running

    func run() async {
        defer { if !pictureInPicture { listening = false } }
        if let homeKit {
            await runHomeKit(homeKit)
            return
        }
        if isDemo {
            if still == nil { still = await Self.sample(source.demoSample) }
            status = demoStatus
            while still != nil {
                try? await Task.sleep(for: Self.fallbackEvery)
                if Task.isCancelled { return }
                stillAt = Date()
            }
            return
        }
        guard case .server(let client) = backend else { return }
        if let stills, !watching {
            switch stills {
            case .onWake:
                if !frozen { await pictures(client, every: Self.pictureEvery, until: .distantFuture, once: true) }
            case .every(let every):
                if frozen { try? await Task.sleep(for: .seconds(every)) }
                await pictures(client, every: .seconds(every), until: .distantFuture)
            }
            return
        }
        defer { if !pictureInPicture { end() } }
        var failures = 0
        while !Task.isCancelled {
            if status != .picture { status = .connecting }
            _ = await loadStill(client)
            let played = await playAnyLive(client)
            failures = played ? 0 : failures + 1
            end()
            guard !Task.isCancelled else { return }
            if still != nil { status = .picture }
            liveUnavailable = !played
            let wait = played ? Self.retrySoon[0] : Self.retrySoon.indices.contains(failures - 1) ? Self.retrySoon[failures - 1] : Self.retryLive
            Self.log.notice("\(self.source.name, privacy: .public): \(played ? "live stopped" : "live unavailable", privacy: .public), stills every 10 s, trying live again in \(Int(wait)) s")
            await pictures(client, every: Self.fallbackEvery, until: Date().addingTimeInterval(wait))
            guard status != .offline else { return }
        }
    }

    /// Plays HLS, or MJPEG for an integration's camera whose HLS fails, reconnecting when the video freezes. False
    /// when neither ever played.
    private func playAnyLive(_ client: APIClient) async -> Bool {
        var played = false, drops = 0, mjpeg = false
        while drops <= Self.reconnects, !Task.isCancelled {
            do {
                if mjpeg { try await playMJPEG(client) } else { try await playLive(client) }
                Self.log.notice("\(self.source.name, privacy: .public) \(mjpeg ? "MJPEG" : "HLS", privacy: .public) stopped after playing")
                played = true
                drops += 1
            } catch {
                guard !Task.isCancelled else { break }
                Self.log.notice("\(self.source.name, privacy: .public) did not play \(mjpeg ? "MJPEG" : "HLS", privacy: .public): \(error.localizedDescription, privacy: .public)")
                end()
                if status == .live { status = still != nil ? .picture : .connecting }
                guard !mjpeg, case .device = source.origin else { break }
                mjpeg = true
            }
        }
        return played
    }

    /// Loads a first picture, decoded off the main thread, before the tile first scrolls into view.
    func prepare() async {
        guard still == nil else { return }
        if let homeKit {
            if let sample = homeKit.sample {
                still = await Self.sample(sample)
            } else if homeKit.snapshot == nil {
                _ = await homeKit.takeSnapshot()
            }
        } else if isDemo {
            still = await Self.sample(source.demoSample)
        } else if case .server(let client) = backend {
            _ = await loadStill(client)
        }
        if status == .connecting, still != nil || homeKit?.snapshot != nil { status = .picture }
    }

    private static func sample(_ name: String?) async -> UIImage? {
        guard let name else { return nil }
        return await Task.detached { UIImage(named: name)?.preparingForDisplay() }.value
    }

    func retry() {
        status = .connecting
        attempt += 1
    }

    /// A camera on stills takes a fresh one whenever the screen wakes, whatever its interval.
    func refresh() {
        guard stills != nil, !watching else { return }
        frozen = false
        attempt += 1
    }

    /// A camera on stills plays live for two minutes, then settles back, or once the full screen view holding it closes.
    func watch() {
        guard stills != nil else { return }
        if !watching {
            watching = true
            status = .connecting
            attempt += 1
        }
        watchTimer?.cancel()
        guard !held else { return }
        watchTimer = Task { [weak self] in
            try? await Task.sleep(for: Self.watchFor)
            guard !Task.isCancelled else { return }
            self?.settle()
        }
    }

    /// Keeps a camera on stills live while the full screen view shows it.
    func hold(_ held: Bool) {
        self.held = held
        if isDemo, still != nil { status = demoStatus }
        if held || watching { watch() }
    }

    /// The demo home's cameras have only a still, which plays as live full screen, where `CameraPicture` drifts it.
    private var demoStatus: Status { still == nil ? .offline : held ? .live : .picture }

    /// A camera on stills playing live goes back to its stills, holding the last live frame, unless it is full screen or in Picture in Picture.
    func settle() {
        guard watching, !pictureInPicture, !held else { return }
        watchTimer?.cancel()
        watching = false
        if status == .live, let frame = liveFrame() {
            still = frame
            frozen = true
        }
        status = still != nil || homeKit?.snapshot != nil ? .picture : .connecting
        attempt += 1
    }

    private func pictures(_ client: APIClient, every: Duration, until: Date, once: Bool = false) async {
        var failures = 0
        while !Task.isCancelled, Date() < until {
            await Self.untilAwake()
            retrieving = true
            let loaded = await loadStill(client)
            retrieving = false
            if loaded {
                failures = 0
                status = .picture
                if once { return }
            } else {
                failures += 1
                if failures >= Self.pictureFailures {
                    status = .offline
                    return
                }
            }
            try? await Task.sleep(for: every)
        }
    }

    private static func untilAwake() async {
        while !Task.isCancelled, resting || UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func runHomeKit(_ camera: HomeKitCamera) async {
        if let sample = camera.sample {
            if still == nil { still = await Self.sample(sample) }
            status = demoStatus
            return
        }
        if let stills, !watching {
            var failures = 0
            var quick = 0
            while !Task.isCancelled {
                await Self.untilAwake()
                retrieving = true
                let took = await camera.takeSnapshot()
                retrieving = false
                if took {
                    quick = 0
                    frozen = false
                    failures = 0
                    status = .picture
                    if stills == .onWake { return }
                } else if camera.snapshot == nil || !camera.reachable {
                    failures += 1
                    guard failures < Self.pictureFailures else {
                        status = .offline
                        return
                    }
                }
                if !took, quick < 3 {
                    quick += 1
                    try? await Task.sleep(for: .seconds(2))
                    continue
                }
                quick = 0
                if case .every(let every) = stills { try? await Task.sleep(for: .seconds(every)) } else { try? await Task.sleep(for: Self.pictureEvery) }
            }
            return
        }
        camera.watch()
        defer { camera.unwatch() }
        var waiting = ContinuousClock.now, refreshed = ContinuousClock.now
        if camera.snapshot == nil { Task { _ = await camera.takeSnapshot() } }
        while !Task.isCancelled {
            status = camera.stream != nil ? .live : !camera.reachable ? .offline : camera.snapshot != nil ? .picture : .connecting
            if status == .offline { return }
            let now = ContinuousClock.now
            if status == .live {
                waiting = now
            } else if !Self.resting, UIApplication.shared.applicationState == .active {
                if status == .picture { liveUnavailable = camera.failures >= 2 || now - waiting > Self.homeKitPatience }
                if now - refreshed > Self.homeKitStillEvery {
                    refreshed = now
                    Task { _ = await camera.takeSnapshot() }
                }
            }
            try? await Task.sleep(for: .milliseconds(400))
        }
    }

    private func loadStill(_ client: APIClient) async -> Bool {
        guard let path = source.snapshotPath, let data = try? await client.still(path),
              let image = await Task.detached(operation: { UIImage(data: data)?.preparingForDisplay() }).value else { return false }
        still = image
        frozen = false
        return true
    }

    /// Plays until the first painted frame, then returns once the video stops moving. Throws when it never starts.
    private func playLive(_ client: APIClient) async throws {
        let (url, headers) = client.playable(try await source.playlistPath(client))
        let item = AVPlayerItem(asset: AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers]))
        item.preferredForwardBufferDuration = 2
        let player = AVPlayer(playerItem: item)
        player.isMuted = !listening
        player.preventsDisplaySleepDuringVideoPlayback = false
        if stills != nil {
            let frames = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            item.add(frames)
            self.frames = frames
        }
        self.player = player
        DisplayHolds.track(player)
        player.play()

        let started = ContinuousClock.now
        while item.presentationSize == .zero || player.timeControlStatus != .playing {
            try Task.checkCancellation()
            if item.status == .failed { throw item.error ?? Failure(errorDescription: "The stream failed.") }
            if ContinuousClock.now - started > Self.firstFrame { throw Failure(errorDescription: "No picture arrived.") }
            try await Task.sleep(for: .milliseconds(250))
        }
        if item.duration.isNumeric, item.duration.seconds > 0 { throw Failure(errorDescription: "Hearth sent a recording, not live video.") }
        status = .live
        Self.log.notice("\(self.source.name, privacy: .public) is playing HLS")
        hasSound = Self.audible(item)

        var last = item.currentTime(), moved = Date()
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            if item.status == .failed { return }
            if Self.audible(item) != hasSound { hasSound.toggle() }
            let now = item.currentTime()
            if now != last {
                last = now
                moved = Date()
            } else if UIApplication.shared.applicationState != .active || pictureInPicture || Self.resting {
                moved = Date()
            } else if Date().timeIntervalSince(moved) > Self.still {
                return
            }
            if Self.resting {
                if player.timeControlStatus != .paused { player.pause() }
            } else if player.timeControlStatus == .paused, UIApplication.shared.applicationState == .active, !pictureInPicture {
                player.play()
            }
        }
    }

    /// Shows the MJPEG Home Assistant makes of a camera, live once the picture keeps changing, which it never does for a
    /// camera that only keeps stills. Returns once it freezes; throws when it never moves.
    private func playMJPEG(_ client: APIClient) async throws {
        var moving = false
        while !Task.isCancelled {
            do {
                try await readMJPEG(client) { moving = true }
            } catch {
                if moving { return }
                throw error
            }
            await Self.untilAwake()
        }
    }

    /// Reads MJPEG, returning only when the wall rests or the app leaves the front; it throws when the stream ends,
    /// freezes or never moves. HTTP's idle timeout ends one that stops sending.
    private func readMJPEG(_ client: APIClient, moved: () -> Void) async throws {
        guard case .device(let id) = source.origin else { throw Failure(errorDescription: "Only an integration's camera has MJPEG.") }
        let (url, headers) = client.playable("/api/devices/\(APIClient.escape(id))/camera")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.mjpegMotion)
        headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Failure(errorDescription: "Hearth answered with \(code).") }
        var splitter = JPEGSplitter(), last: Data?, changes: [Date] = [], frames = 0
        var opened: Date?, changed = Date()
        for try await byte in bytes {
            guard let frame = splitter.append(byte) else { continue }
            if Self.resting || UIApplication.shared.applicationState != .active { return }
            let now = Date()
            frames += 1
            if opened == nil { opened = now }
            if frame != last, let image = await Task.detached(operation: { UIImage(data: frame)?.preparingForDisplay() }).value {
                last = frame
                changed = now
                changes = changes.filter { now.timeIntervalSince($0) < Self.mjpegMotion } + [now]
                if status != .live, changes.count >= Self.mjpegChanges {
                    status = .live
                    Self.log.notice("\(self.source.name, privacy: .public) is playing MJPEG")
                    moved()
                }
                // Until it counts as live, frames stay off screen so stills keep their 10 second pace.
                if status == .live {
                    still = image
                    frozen = false
                }
            }
            if status == .live, now.timeIntervalSince(changed) > Self.mjpegStill { throw Failure(errorDescription: "The MJPEG stream froze.") }
            if status != .live, let opened, now.timeIntervalSince(opened) > Self.mjpegMotion {
                throw Failure(errorDescription: "The picture changed \(changes.count) times in \(frames) frames over \(Int(Self.mjpegMotion)) s, so it is stills, not video.")
            }
        }
        throw Failure(errorDescription: "The MJPEG stream ended.")
    }

    private func end() {
        pip?.stopPictureInPicture()
        pip = nil
        player?.pause()
        player = nil
        frames = nil
        if hasSound { hasSound = false }
        Self.updateAudioSession()
    }

    private static func audible(_ item: AVPlayerItem) -> Bool {
        item.tracks.contains { $0.isEnabled && $0.assetTrack?.mediaType == .audio }
    }

    private func liveFrame() -> UIImage? {
        if homeKit != nil {
            guard let view = homeKitView, view.cameraSource is HMCameraStream else { return nil }
            return Self.image(view)
        }
        guard let frames, let buffer = frames.copyPixelBuffer(forItemTime: frames.itemTime(forHostTime: CACurrentMediaTime()), itemTimeForDisplay: nil) else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        return Self.frameContext.createCGImage(image, from: image.extent).map { UIImage(cgImage: $0) }
    }

    /// Starts or stops talking through the camera once the microphone may be used, hearing the camera while talking.
    func toggleTalking() async throws {
        guard !talking else {
            talking = false
            return
        }
        if !isDemo {
            guard await AVAudioApplication.requestRecordPermission() else { throw Failure(errorDescription: "Allow Hearth to use the microphone in Settings, then try again.") }
            try Self.configureAudio(talking: true)
        }
        talking = true
        listening = true
    }

    // MARK: Saving

    /// Keeps a full-size picture from the camera in Photos, asking only to add to the library.
    func saveSnapshot() async throws {
        let data: Data
        if homeKit != nil, !isDemo {
            guard let view = homeKitView, view.cameraSource != nil, let jpeg = Self.image(view)?.jpegData(compressionQuality: 0.92) else { throw Failure(errorDescription: "There is no picture to save.") }
            data = jpeg
        } else if case .server(let client) = backend, !isDemo, let path = source.snapshotPath {
            data = try await client.download(path)
        } else {
            guard let jpeg = still?.jpegData(compressionQuality: 0.92) else { throw Failure(errorDescription: "There is no picture to save.") }
            data = jpeg
        }
        let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard access == .authorized || access == .limited else { throw Failure(errorDescription: "Allow Hearth to add to Photos in Settings, then try again.") }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }

    /// What the Apple Home camera's view shows now.
    func homeKitStill() -> UIImage? {
        guard let view = homeKitView, view.cameraSource != nil else { return nil }
        return Self.image(view)
    }

    private static func image(_ view: UIView) -> UIImage? {
        guard !view.bounds.isEmpty else { return nil }
        let format = UIGraphicsImageRendererFormat(for: view.traitCollection)
        return UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
        }
    }

    // MARK: Picture in Picture

    /// Picture in Picture follows the player layer of the view that offers it, kept here so it outlives that view.
    func offerPictureInPicture(from layer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported(), pip?.playerLayer !== layer else { return }
        let controller = AVPictureInPictureController(playerLayer: layer)
        let delegate = PictureInPictureDelegate(
            changed: { [weak self] active in self?.pictureInPicture = active },
            restore: { [weak self] in self?.restore = true }
        )
        controller?.delegate = delegate
        controller?.canStartPictureInPictureAutomaticallyFromInline = true
        pip = controller
        pipDelegate = delegate
        Self.updateAudioSession()
    }

    func togglePictureInPicture() {
        guard let pip else { return }
        if pip.isPictureInPictureActive { pip.stopPictureInPicture() } else { pip.startPictureInPicture() }
    }

    /// Talking records and plays through the speaker; listening plays even with the Ring/Silent switch on silent and
    /// stops other audio; Picture in Picture alone needs playback, mixed with whatever else is playing.
    private static func updateAudioSession() {
        let feeds = feeds.allObjects.filter { !$0.isDemo }
        if feeds.contains(where: \.talking) {
            try? configureAudio(talking: true)
        } else if feeds.contains(where: \.listening) {
            try? configureAudio(talking: false)
        } else if feeds.contains(where: { $0.pip != nil }) {
            try? configureAudio(talking: false, mixing: true)
        } else if audioActive {
            audioActive = false
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private static func configureAudio(talking: Bool, mixing: Bool = false) throws {
        let session = AVAudioSession.sharedInstance()
        if talking {
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
        } else {
            try session.setCategory(.playback, mode: .moviePlayback, options: mixing ? [.mixWithOthers] : [])
        }
        try session.setActive(true)
        audioActive = true
    }
}

@MainActor
private final class PictureInPictureDelegate: NSObject, AVPictureInPictureControllerDelegate {
    let changed: @MainActor (Bool) -> Void
    let restore: @MainActor () -> Void

    init(changed: @escaping @MainActor (Bool) -> Void, restore: @escaping @MainActor () -> Void) {
        self.changed = changed
        self.restore = restore
    }

    func pictureInPictureControllerWillStartPictureInPicture(_ controller: AVPictureInPictureController) {
        changed(true)
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        changed(false)
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion: @escaping (Bool) -> Void) {
        restore()
        completion(true)
    }
}

/// Cuts the JPEGs out of an MJPEG stream by their start and end markers, whatever boundary separates them.
private struct JPEGSplitter {
    private static let largest = 8_000_000
    private var frame: [UInt8] = []
    private var inFrame = false
    private var previous: UInt8 = 0

    mutating func append(_ byte: UInt8) -> Data? {
        defer { previous = byte }
        guard inFrame else {
            if previous == 0xFF, byte == 0xD8 {
                inFrame = true
                frame = [0xFF, 0xD8]
            }
            return nil
        }
        frame.append(byte)
        if previous == 0xFF, byte == 0xD9 {
            inFrame = false
            return Data(frame)
        }
        if frame.count > Self.largest { inFrame = false }
        return nil
    }
}
