import UserNotifications

/// Adds the camera's snapshot to a notification whose payload names a `cameraId`, fetched from Hearth with the shared token.
final class NotificationService: UNNotificationServiceExtension {
    private let delivery = Delivery()

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return contentHandler(request.content) }
        delivery.start(content, contentHandler)
        guard let camera = content.userInfo["cameraId"] as? String, case .server(let url) = AppGroup.connection else { return delivery.finish(nil) }
        let client = APIClient(server: url, token: Keychain.token())
        Task { [delivery] in delivery.finish(try? await client.cameraSnapshot(camera)) }
    }

    override func serviceExtensionTimeWillExpire() {
        delivery.finish(nil)
    }
}

/// Hands the content back exactly once, with the snapshot when it arrived in time.
private final class Delivery: @unchecked Sendable {
    private let lock = NSLock()
    private var content: UNMutableNotificationContent?
    private var handler: ((UNNotificationContent) -> Void)?

    func start(_ content: UNMutableNotificationContent, _ handler: @escaping (UNNotificationContent) -> Void) {
        lock.withLock { self.content = content; self.handler = handler }
    }

    func finish(_ snapshot: Data?) {
        let (content, handler) = lock.withLock {
            defer { self.content = nil; self.handler = nil }
            return (self.content, self.handler)
        }
        guard let content, let handler else { return }
        if let snapshot, let attachment = Self.attachment(snapshot) { content.attachments = [attachment] }
        handler(content)
    }

    private static func attachment(_ data: Data) -> UNNotificationAttachment? {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jpg")
        guard (try? data.write(to: url)) != nil else { return nil }
        return try? UNNotificationAttachment(identifier: "snapshot", url: url)
    }
}
