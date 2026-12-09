import Foundation
import Observation

/// A command that opens the home, handed to the app so the person confirms it there with a hold or the household PIN.
struct PendingCommand: Codable, Hashable, Sendable, Identifiable {
    var deviceId: String
    var command: DeviceCommand

    var id: String { deviceId }
}

/// Commands waiting for the app. An intent running in the app sets `pending`; one running in an extension leaves it in
/// the app group, where the app picks it up as it comes to the front.
@MainActor
@Observable
final class IntentInbox {
    static let shared = IntentInbox()
    private static let key = "pendingCommand", cameraKey = "pendingCamera"

    var pending: PendingCommand?
    /// A camera to open full screen, named by a notification's `cameraId` or by the doorbell or camera it is about.
    var camera: String?

    static func post(_ command: PendingCommand) {
        if Bundle.main.bundleURL.pathExtension == "appex" {
            AppGroup.defaults.set(try? JSONEncoder().encode(command), forKey: key)
        } else {
            shared.pending = command
        }
    }

    static func show(camera id: String) {
        if Bundle.main.bundleURL.pathExtension == "appex" {
            AppGroup.defaults.set(id, forKey: cameraKey)
        } else {
            shared.camera = id
        }
    }

    func collect() {
        let defaults = AppGroup.defaults
        if let id = defaults.string(forKey: Self.cameraKey) {
            defaults.removeObject(forKey: Self.cameraKey)
            camera = id
        }
        guard let data = defaults.data(forKey: Self.key) else { return }
        defaults.removeObject(forKey: Self.key)
        pending = try? JSONDecoder().decode(PendingCommand.self, from: data)
    }
}
