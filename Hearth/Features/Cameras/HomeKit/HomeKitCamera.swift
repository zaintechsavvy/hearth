import HomeKit
import Observation

/// One camera in Apple Home, or the demo home's sample. HomeKit gives each camera a single stream and snapshot control,
/// so every feed showing it shares this: the stream runs while anyone watches, and a snapshot asked for twice is taken once.
@MainActor
@Observable
final class HomeKitCamera: NSObject, Identifiable {
    private static let snapshotTimeout: Duration = .seconds(20)
    private static let restartAfter: Duration = .seconds(10)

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
    var listening = false {
        didSet { applyAudio() }
    }
    /// Sends this device's microphone to the camera's speaker, which also plays the camera's sound.
    var talking = false {
        didSet { applyAudio() }
    }

    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var waiting: [CheckedContinuation<Bool, Never>] = []
    @ObservationIgnored private var asked = 0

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
        if watchers == 1, !CameraFeed.resting { profile?.streamControl?.startStream() }
    }

    func unwatch() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        profile?.streamControl?.stopStream()
        stream = nil
        listening = false
        talking = false
    }

    /// Stops the stream while the wall rests and starts it again for anyone still watching once it wakes.
    func restChanged() {
        guard watchers > 0, let control = profile?.streamControl else { return }
        if CameraFeed.resting {
            control.stopStream()
            stream = nil
        } else if stream == nil {
            control.startStream()
        }
    }

    private func started(_ control: HMCameraStreamControl) {
        guard watchers > 0, !CameraFeed.resting else { return control.stopStream() }
        stream = control.cameraStream
        applyAudio()
    }

    private func stopped(_ control: HMCameraStreamControl) {
        stream = nil
        Task {
            try? await Task.sleep(for: Self.restartAfter)
            if watchers > 0, stream == nil, reachable, !CameraFeed.resting { control.startStream() }
        }
    }

    private func applyAudio() {
        stream?.updateAudioStreamSetting(talking ? .bidirectionalAudioAllowed : listening ? .incomingAudioAllowed : .muted) { _ in }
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
        Task { @MainActor in stopped(control) }
    }

    nonisolated func cameraSnapshotControl(_ control: HMCameraSnapshotControl, didTake snapshot: HMCameraSnapshot?, error: (any Error)?) {
        Task { @MainActor in finishSnapshot(snapshot) }
    }

    nonisolated func cameraSnapshotControlDidUpdateMostRecentSnapshot(_ control: HMCameraSnapshotControl) {
        let latest = control.mostRecentSnapshot
        Task { @MainActor in if let latest { snapshot = latest } }
    }
}
