import Foundation
import UserNotifications

/// The notification categories and the APNs token, which the server keeps beside its Web Push subscriptions.
@MainActor
enum Push {
    nonisolated static let openGarage = "open-garage", viewCamera = "view-camera", closeDoor = "close-door", dismiss = "dismiss"
    nonisolated static let doorbell = "doorbell", leftOpen = "left-open"
    private static let key = "apnsToken"

    static var categories: Set<UNNotificationCategory> {
        let open = UNNotificationAction(identifier: openGarage, title: "Open garage", options: [.foreground, .authenticationRequired], icon: .init(systemImageName: "door.garage.open"))
        let camera = UNNotificationAction(identifier: viewCamera, title: "View camera", options: [.foreground], icon: .init(systemImageName: "video"))
        let close = UNNotificationAction(identifier: closeDoor, title: "Close", options: [], icon: .init(systemImageName: "arrow.down.to.line"))
        let dismiss = UNNotificationAction(identifier: dismiss, title: "Dismiss", options: [], icon: .init(systemImageName: "xmark"))
        return [
            UNNotificationCategory(identifier: "garage", actions: [open, camera], intentIdentifiers: []),
            UNNotificationCategory(identifier: doorbell, actions: [camera, dismiss], intentIdentifiers: []),
            UNNotificationCategory(identifier: leftOpen, actions: [close], intentIdentifiers: []),
            UNNotificationCategory(identifier: "camera", actions: [camera], intentIdentifiers: []),
        ]
    }

    static var token: String? {
        get { AppGroup.defaults.string(forKey: key) }
        set { AppGroup.defaults.set(newValue, forKey: key) }
    }

    /// What the server last said it pushes itself, so the app does not post the same alert twice.
    static var server: ServerPush {
        get { ServerPush(push: AppGroup.defaults.bool(forKey: "serverPush"), leftOpen: AppGroup.defaults.bool(forKey: "serverLeftOpen")) }
        set {
            AppGroup.defaults.set(newValue.push, forKey: "serverPush")
            AppGroup.defaults.set(newValue.leftOpen, forKey: "serverLeftOpen")
        }
    }

    static var environment: String {
        #if DEBUG
        "sandbox"
        #else
        "production"
        #endif
    }

    /// Asks quietly, so alerts arrive in Notification Center until the person chooses to make them prominent.
    static func register() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge, .provisional])
        guard let token, case .server(let url) = AppGroup.connection else { return }
        do { server = try await APIClient(server: url, token: Keychain.token()).pushToken(token, environment: environment) ?? .none } catch {}
    }

    static func unregister(_ client: APIClient) async {
        server = .none
        guard let token else { return }
        _ = try? await client.pushToken(token, environment: environment, register: false)
    }
}

/// What the server pushes to this app through APNs: Live Activity updates and alerts on change, and doors left open.
struct ServerPush: Codable, Sendable {
    static let none = ServerPush(push: false, leftOpen: false)

    var push: Bool
    var leftOpen: Bool
}

/// A Live Activity's push token for `/api/v1/push/live-activity`, with what the activity shows now.
struct LiveActivityRegistration: Encodable, Sendable {
    struct Shown: Encodable, Sendable {
        var state: String
        var since: String
        var endsAt: String?
        var moving: Bool
    }

    var activityId: String
    var token: String
    var kind: String
    var deviceId: String
    var environment: String
    var shown: Shown
}

extension UNNotificationAttachment {
    /// A camera still, written to a file of its own because the notification moves it into its store.
    static func snapshot(_ data: Data) -> UNNotificationAttachment? {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jpg")
        guard (try? data.write(to: url)) != nil else { return nil }
        return try? UNNotificationAttachment(identifier: "snapshot", url: url)
    }
}
