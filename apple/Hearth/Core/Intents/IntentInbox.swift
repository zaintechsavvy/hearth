import Foundation
import Observation

/// A command that opens the home, handed to the app so the person confirms it there with a hold or the household PIN.
struct PendingCommand: Codable, Hashable, Sendable, Identifiable {
    var deviceId: String
    var command: DeviceCommand

    var id: String { deviceId }
}

/// Commands waiting for the app, from an intent or a notification action, to be confirmed on screen.
@MainActor
@Observable
final class IntentInbox {
    static let shared = IntentInbox()

    var pending: PendingCommand?
    /// A camera to open full screen, named by a notification's `cameraId` or by the doorbell or camera it is about.
    var camera: String?

    static func post(_ command: PendingCommand) { shared.pending = command }
}
