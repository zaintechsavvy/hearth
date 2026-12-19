import HomeKit
import Observation
import OSLog

/// One camera in Apple Home, or the demo home's sample. HomeKit gives each camera a single stream and snapshot control,
/// so every feed showing it shares this: the stream runs while anyone watches, and a snapshot asked for twice is taken once.
@MainActor
@Observable
final class HomeKitCamera: NSObject, Identifiable {
    private static let snapshotTimeout: Duration = .seconds(20)
    /// How long to wait before starting a stream again after each failed start in a row.
    private static let restartAfter: [Duration] = [.seconds(1), .seconds(5), .seconds(15), .seconds(30)]
    nonisolated private static let log = Logger(subsystem: "Hearth", category: "HomeKitCamera")

    let id: String
    let sample: String?
    @ObservationIgnored let profile: HMCameraProfile?
    private(set) var name: String
    private(set) var room: String?
    private(set) var home: String?
    private(set) var reachable: Bool
    private(set) var isDoorbell = false
    private(set) var stream: HMCameraStream?
    private(set) var snapshot: HMCameraSnapshot?
    /// Streams that failed to start in a row since anyone began watching.
    private(set) var failures = 0
    var listening = false {
        didSet { if listening != oldValue { applyAudio() } }
    }
    /// Sends this device's microphone to the camera's speaker, which also plays the camera's sound.
    var talking = false {
        didSet { if talking != oldValue { applyAudio() } }
    }

    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var waiting: [CheckedContinuation<Bool, Never>] = []
    @ObservationIgnored private var asked = 0
    @ObservationIgnored private var restart: Task<Void, Never>?

    init(profile: HMCameraProfile, home: HMHome) {
        id = profile.accessory?.uniqueIdentifier.uuidString ?? profile.uniqueIdentifier.uuidString
        sample = nil
        self.profile = profile
        name = profile.accessory?.name ?? "Camera"
        reachable = false
        super.init()
        profile.streamControl?.delegate = self
        profile.snapshotControl?.delegate = self
        snapshot = profile.snapshotControl?.mostRecentSnapshot
        update(home: home)
    }

    init(sample: String, id: String, name: String, room: String) {
        self.id = id
        self.sample = sample
        profile = nil
        self.name = name
        self.room = room
        home = "Demo home"
        reachable = true
    }

    var canListen: Bool { stream != nil && profile?.microphoneControl != nil }
    var canTalk: Bool { stream != nil && profile?.speakerControl != nil }

    func update(home: HMHome) {
        guard let accessory = profile?.accessory else { return }
        name = accessory.name
        room = accessory.room?.name
        self.home = home.name
        reachable = accessory.isReachable
        isDoorbell = accessory.services.contains { $0.serviceType == HMServiceTypeDoorbell }
    }

    // MARK: Streaming

    func watch() {
        watchers += 1
        if watchers == 1, !CameraFeed.resting { start() }
    }

    func unwatch() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        restart?.cancel()
        profile?.streamControl?.stopStream()
        stream = nil
        failures = 0
        listening = false
        talking = false
    }

    private func start() {
        guard let control = profile?.streamControl else { return Self.log.error("\(self.name, privacy: .public) has no stream control") }
        Self.log.info("Starting \(self.name, privacy: .public)'s stream, state \(control.streamState.rawValue)")
        control.startStream()
    }

    /// Stops the stream while the wall rests and starts it again for anyone still watching once it wakes.
    func restChanged() {
        guard watchers > 0, let control = profile?.streamControl else { return }
        if CameraFeed.resting {
            control.stopStream()
            stream = nil
        } else if stream == nil {
            start()
        }
    }

    private func started(_ control: HMCameraStreamControl) {
        guard watchers > 0, !CameraFeed.resting else { return control.stopStream() }
        Self.log.info("\(self.name, privacy: .public)'s stream started")
        failures = 0
        stream = control.cameraStream
        applyAudio()
    }

    /// A stream that stops while someone watches starts again, waiting longer after each start that fails.
    private func stopped(_ control: HMCameraStreamControl, error: (any Error)?) {
        let wasStreaming = stream != nil
        stream = nil
        if let error {
            Self.log.error("\(self.name, privacy: .public)'s stream stopped: \(error.localizedDescription, privacy: .public)")
        } else {
            Self.log.info("\(self.name, privacy: .public)'s stream stopped")
        }
        guard watchers > 0, !CameraFeed.resting else { return }
        if !wasStreaming { failures += 1 }
        let wait = Self.restartAfter[min(wasStreaming ? 0 : failures, Self.restartAfter.count - 1)]
        restart?.cancel()
        restart = Task {
            try? await Task.sleep(for: wait)
            if !Task.isCancelled, watchers > 0, stream == nil, reachable, !CameraFeed.resting { start() }
        }
    }

    /// The stream starts muted. Hearing it also unmutes the camera's microphone, and talking its speaker, as the Home app
    /// does: a camera whose microphone was left muted streams silence.
    private func applyAudio() {
        guard let stream else { return }
        let setting: HMCameraAudioStreamSetting = talking ? .bidirectionalAudioAllowed : listening ? .incomingAudioAllowed : .muted
        let name = name
        stream.updateAudioStreamSetting(setting) { error in
            if let error { Self.log.warning("Could not set \(name, privacy: .public)'s sound to \(setting.rawValue): \(error.localizedDescription, privacy: .public)") }
        }
        if listening { unmute(profile?.microphoneControl, "microphone") }
        if talking { unmute(profile?.speakerControl, "speaker") }
    }

    private func unmute(_ control: HMCameraAudioControl?, _ part: String) {
        guard let mute = control?.mute, mute.properties.contains(HMCharacteristicPropertyWritable) else { return }
        let name = name
        mute.readValue { error in
            guard error == nil, mute.value as? Bool == true else { return }
            mute.writeValue(false) { error in
                if let error { Self.log.warning("Could not unmute \(name, privacy: .public)'s \(part, privacy: .public): \(error.localizedDescription, privacy: .public)") }
            }
        }
    }

    // MARK: Snapshots

    /// Asks the camera for a fresh picture, true once it arrives.
    func takeSnapshot() async -> Bool {
        guard let control = profile?.snapshotControl else { return false }
        return await withCheckedContinuation { continuation in
            waiting.append(continuation)
            guard waiting.count == 1 else { return }
            asked += 1
            let round = asked
            control.takeSnapshot()
            Task {
                try? await Task.sleep(for: Self.snapshotTimeout)
                if asked == round { finishSnapshot(nil) }
            }
        }
    }

    private func finishSnapshot(_ taken: HMCameraSnapshot?) {
        if let taken { snapshot = taken }
        let waiting = waiting
        self.waiting = []
        waiting.forEach { $0.resume(returning: taken != nil) }
    }
}

extension HomeKitCamera: HMCameraStreamControlDelegate, HMCameraSnapshotControlDelegate {
    nonisolated func cameraStreamControlDidStartStream(_ control: HMCameraStreamControl) {
        Task { @MainActor in started(control) }
    }

    nonisolated func cameraStreamControl(_ control: HMCameraStreamControl, didStopStreamWithError error: (any Error)?) {
        Task { @MainActor in stopped(control, error: error) }
    }

    nonisolated func cameraSnapshotControl(_ control: HMCameraSnapshotControl, didTake snapshot: HMCameraSnapshot?, error: (any Error)?) {
        Task { @MainActor in finishSnapshot(snapshot) }
    }

    nonisolated func cameraSnapshotControlDidUpdateMostRecentSnapshot(_ control: HMCameraSnapshotControl) {
        let latest = control.mostRecentSnapshot
        Task { @MainActor in if let latest { snapshot = latest } }
    }
}
