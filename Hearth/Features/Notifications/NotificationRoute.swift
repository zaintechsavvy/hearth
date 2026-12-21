import Observation

/// Where a notification's action opens the app: a device's controls, where an Open garage is held or given the
/// household PIN, or a camera full screen.
@MainActor
@Observable
final class NotificationRoute {
    static let shared = NotificationRoute()

    var device: String?
    /// Named by a notification's `cameraId`, or by the doorbell or camera it is about.
    var camera: String?
}
