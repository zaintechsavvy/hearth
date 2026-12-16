import UIKit
import UserNotifications

/// Local notifications for what the home stream reports while the app runs, in front or in the background: a doorbell
/// ring, a door or the garage left open, a jammed lock, and a leak or smoke, each only if it is on in Settings,
/// Notifications. The wording follows the server's `monitor/alerts.ts`. Anything already so when the app first sees the
/// home stays quiet, as does a door that was open long before. Alerts the server pushes through APNs (`Push.server`) are
/// left to it. Doors are judged only on a home the stream just reported, and a door's "still open" notification is
/// taken back once it is seen closed.
@MainActor
final class HomeAlerts {
    private let store: HomeStore
    private var seen: [String: Device]?
    private var openSince: [String: Date] = [:]
    private var sent: Set<String> = []
    private var alerts: HomeSettings.Alerts?
    private var alertsAt = Date.distantPast
    private let started = Date()

    private static let fresh: TimeInterval = 60
    private static let entries: Set<String> = ["garage", "door", "gate"]
    private static let openSensors: Set<String> = ["door", "garage", "opening"]

    init(store: HomeStore) { self.store = store }

    /// Watches until cancelled: every change to the home, and a tick for doors that stay open.
    func watch() async {
        let ticker = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                await check(store.snapshot)
            }
        }
        defer { ticker.cancel() }
        for await snapshot in Observations({ self.store.snapshot }) { await check(snapshot) }
    }

    private func check(_ snapshot: HomeSnapshot?) async {
        guard let snapshot else { return }
        let previous = seen
        seen = Dictionary(snapshot.devices.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard let alerts = await settings() else { return }
        let now = Date(), current = store.isCurrent, server = Push.server
        if current { await takeBackLeftOpen(snapshot) }
        for device in snapshot.devices {
            let before = previous?[device.id]
            switch device {
            case _ where server.push: break
            case .event(let bell) where bell.eventClass == "doorbell" && alerts.doorbell:
                guard let last = bell.last, case .event(let old)? = before, old.last != last, let at = ISO8601.parse(last), now.timeIntervalSince(at) < Self.fresh else { break }
                await post("ring:\(bell.id):\(last)", .doorbell(bell), snapshot)
            case .binarySensor(let sensor) where ["leak", "smoke"].contains(sensor.sensorClass) && alerts.safety:
                guard sensor.active, case .binarySensor(let old)? = before, !old.active else { break }
                await post("safety:\(sensor.id):\(now.timeIntervalSince1970)", .safety(sensor), snapshot)
            case .lock(let lock) where lock.state == "jammed" && alerts.locks:
                guard case .lock(let old)? = before, old.state != "jammed" else { break }
                await post("jam:\(lock.id):\(now.timeIntervalSince1970)", .jammed(device), snapshot)
            default: break
            }
            guard current, !server.leftOpen else { continue }
            guard open(device) else { openSince[device.id] = nil; continue }
            let since = device.base.changedAt.flatMap(ISO8601.parse) ?? openSince[device.id] ?? now
            openSince[device.id] = since
            let due = since.addingTimeInterval(Double(alerts.openMinutes) * 60)
            if alerts.openMinutes > 0, now >= due, due > started {
                await post("open:\(device.id):\(since.timeIntervalSince1970)", .leftOpen(device, minutes: Int(now.timeIntervalSince(since) / 60)), snapshot)
            }
        }
    }

    /// Removes "still open" notifications, the app's or the server's, for doors the stream now reports shut.
    private func takeBackLeftOpen(_ snapshot: HomeSnapshot) async {
        let center = UNUserNotificationCenter.current()
        let stale = await center.deliveredNotifications().filter { note in
            guard note.request.identifier.hasPrefix("open:") || note.request.content.title.hasSuffix(" is still open"),
                  let id = note.request.content.userInfo["deviceId"] as? String, let device = snapshot.device(id) else { return false }
            return !open(device)
        }
        if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale.map(\.request.identifier)) }
    }

    private func open(_ device: Device) -> Bool {
        switch device {
        case .cover(let cover): Self.entries.contains(cover.coverClass) && cover.state == "open"
        case .binarySensor(let sensor): Self.openSensors.contains(sensor.sensorClass) && sensor.active
        default: false
        }
    }

    /// The household's choices, read again each minute so a change in Settings applies soon.
    private func settings() async -> HomeSettings.Alerts? {
        switch store.backend {
        case .demo: return DemoSettings.shared.settings.alerts
        case .server(let client):
            if Date().timeIntervalSince(alertsAt) > 60, let loaded = try? await client.settings() {
                alerts = loaded.alerts
                alertsAt = Date()
            }
            return alerts
        }
    }

    private func post(_ key: String, _ alert: HomeAlert, _ snapshot: HomeSnapshot) async {
        guard sent.insert(key).inserted else { return }
        let critical = await UNUserNotificationCenter.current().notificationSettings().criticalAlertSetting == .enabled
        let content = alert.content(critical: critical)
        if let camera = alert.camera, let data = await HomeAlert.still(camera, snapshot, store.backend), let attachment = UNNotificationAttachment.snapshot(data) {
            content.attachments = [attachment]
        }
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: key, content: content, trigger: nil))
    }
}

/// One notification's words, category and camera.
struct HomeAlert {
    var title: String
    var body: String
    var category: String?
    var deviceId: String
    var camera: String?
    var urgent = false
    /// A leak or smoke, which rings through silent mode and Focus as a critical alert once the person allows them.
    var safety = false

    static func doorbell(_ bell: Entity<Event>) -> HomeAlert {
        HomeAlert(title: "Someone is at the door", body: [bell.name, bell.room].compactMap(\.self).joined(separator: " · "), category: Push.doorbell, deviceId: bell.id, camera: bell.camera == nil ? nil : bell.id, urgent: true)
    }

    static func safety(_ sensor: Entity<BinarySensor>) -> HomeAlert {
        HomeAlert(title: sensor.sensorClass == "leak" ? "Leak detected" : "Smoke detected", body: sensor.name + (sensor.room.map { " in the \($0.lowercased())" } ?? ""), deviceId: sensor.id, urgent: true, safety: true)
    }

    static func jammed(_ lock: Device) -> HomeAlert {
        HomeAlert(title: "\(lock.name) is jammed", body: "It could not finish locking. Check the door.", deviceId: lock.id, urgent: true)
    }

    static func leftOpen(_ device: Device, minutes: Int) -> HomeAlert {
        let closes = if case .cover = device { true } else { false }
        return HomeAlert(title: "\(device.name) is still open", body: "It has been open for \(minutes) minutes.", category: closes ? Push.leftOpen : nil, deviceId: device.id)
    }

    /// `critical` says whether critical alerts are allowed; without them a leak or smoke stays time sensitive.
    func content(critical: Bool = false) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = safety && critical ? .defaultCritical : .default
        content.threadIdentifier = deviceId
        if let category { content.categoryIdentifier = category }
        if urgent { content.interruptionLevel = safety && critical ? .critical : .timeSensitive }
        content.userInfo = ["deviceId": deviceId, "cameraId": camera].compactMapValues(\.self)
        return content
    }

    /// A still from the camera a notification is about: the demo home's sample, or the server's snapshot.
    static func still(_ camera: String, _ snapshot: HomeSnapshot, _ backend: Backend) async -> Data? {
        switch backend {
        case .demo:
            let link = if case .event(let bell)? = snapshot.device(camera) { bell.camera ?? camera } else { camera }
            return DemoCameras.samples[link].flatMap { UIImage(named: $0) }?.jpegData(compressionQuality: 0.85)
        case .server(let client):
            guard let path = CameraSource(notifying: camera, in: snapshot)?.snapshotPath else { return nil }
            return try? await client.download(path)
        }
    }
}
