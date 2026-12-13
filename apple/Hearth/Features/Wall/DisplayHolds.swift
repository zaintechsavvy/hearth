import AVFoundation
import HomeKit
import UIKit

/// What Hearth is running that can keep iOS from turning the display off, read live for the Auto-Lock row in settings.
@MainActor
enum DisplayHolds {
    private static let sessions = NSHashTable<AVCaptureSession>.weakObjects()
    private static let players = NSHashTable<AVPlayer>.weakObjects()
    private static let cameraViews = NSHashTable<HMCameraView>.weakObjects()
    private static let voices = NSHashTable<VoiceInput>.weakObjects()

    static func track(_ session: AVCaptureSession) { sessions.add(session) }
    static func track(_ player: AVPlayer) { players.add(player) }
    static func track(_ view: HMCameraView) { cameraViews.add(view) }
    static func track(_ voice: VoiceInput) { voices.add(voice) }

    static var holders: [String] {
        var list: [String] = []
        if UIApplication.shared.isIdleTimerDisabled { list.append("Keep the screen awake") }
        if sessions.allObjects.contains(where: \.isRunning) { list.append("Front camera (wake on approach)") }
        if players.allObjects.contains(where: { $0.timeControlStatus == .playing && $0.preventsDisplaySleepDuringVideoPlayback }) { list.append("Video playing") }
        if cameraViews.allObjects.contains(where: { $0.cameraSource is HMCameraStream }) || HomeKitCameras.shared.cameras.contains(where: { $0.stream != nil }) {
            list.append("Apple Home camera streaming")
        }
        if voices.allObjects.contains(where: \.listening) { list.append("Microphone") }
        return list
    }
}
