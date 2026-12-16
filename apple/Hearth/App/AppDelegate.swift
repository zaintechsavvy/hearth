import UIKit
import UserNotifications

/// Registers for notifications, the app's own and the APNs alerts a server with an Apple key sends, and answers their actions.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories(Push.categories)
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Push.token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { await Push.register() }
    }

    /// In front, the doorbell takeover answers a ring, so its notification, the app's or the server's, only waits in Notification Center.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        notification.request.content.categoryIdentifier == Push.doorbell ? [.list] : [.banner, .list, .sound]
    }

    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let deviceId = info["deviceId"] as? String
        switch response.actionIdentifier {
        case Push.openGarage: if let deviceId { IntentInbox.post(PendingCommand(deviceId: deviceId, command: .cover("open"))) }
        case Push.viewCamera: IntentInbox.shared.camera = info["cameraId"] as? String ?? deviceId
        case Push.closeDoor: if let deviceId { try? await HomeService.send(deviceId, .cover("close")) }
        default: break
        }
    }
}
