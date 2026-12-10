import ActivityKit
import SwiftUI
import UserNotifications

/// Starts every Live Activity, sends each kind of notification, and says where to add the widgets, controls, Siri phrases
/// and Focus filter, so all of them can be tried in the demo home or the simulator.
struct ExtrasSettings: View {
    @Environment(HomeStore.self) private var store
    @State private var note: String?

    var body: some View {
        Form {
            Section {
                ExtraRow(title: "Garage", detail: "Opens, then offers Close", symbol: "door.garage.open", tint: .orange) { await garage() }
                ExtraRow(title: "Fan Timer", detail: "Runs for 15 minutes", symbol: "fan.fill", tint: .teal) { await fan() }
                ExtraRow(title: "Doorbell", detail: "Rings the front door", symbol: "bell.fill", tint: .pink) { await doorbell() }
                ExtraRow(title: "Timer", detail: "A 5 minute tea timer", symbol: "timer", tint: .orange) { await timer() }
                Button("End All Live Activities", role: .destructive) { LiveActivityCenter.endAll() }
            } header: {
                Text("Live Activities")
            } footer: {
                Text("On the Lock Screen and in the Dynamic Island.")
            }
            Section {
                ForEach(TestNotification.allCases) { kind in
                    ExtraRow(title: kind.title, detail: kind.detail, symbol: kind.symbol, tint: .blue) { await send(kind) }
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text(note ?? "Each arrives in five seconds. Lock the screen to see it there.")
            }
            Section("Where to Find Them") {
                ForEach(Self.guides, id: \.title) { guide in
                    NavigationLink {
                        List {
                            ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                                Label { Text(step) } icon: { Text("\(index + 1)").font(.body.monospacedDigit().weight(.semibold)).foregroundStyle(.secondary) }
                            }
                        }
                        .navigationTitle(guide.title)
                        .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label { Text(guide.title) } icon: { SettingsChip(symbol: guide.symbol, color: guide.color) }
                    }
                }
            }
        }
        .calmChange(note)
    }

    private static let guides: [(title: String, symbol: String, color: Color, steps: [String])] = [
        ("Widgets", "square.grid.2x2.fill", .blue, [
            "On the Home Screen, touch and hold an empty spot.",
            "Tap Edit at the top left, then Add Widget.",
            "Search for Hearth and add any of its ten widgets.",
            "Touch and hold one and tap Edit Widget to choose what it shows.",
            "StandBy shows the small ones on an iPhone charging on its side.",
        ]),
        ("Lock Screen", "lock.rectangle.fill", .indigo, [
            "Lock with Device, Lock (⌘L) and wake with ⇧⌘H.",
            "Touch and hold the Lock Screen, then tap Customize.",
            "Tap Add Widgets under the clock, then Hearth.",
            "Tap Device, Garage or gate, Door lock, Thermostat or Camera.",
        ]),
        ("Control Center", "switch.2", .gray, [
            "Drag down from the top right corner.",
            "Touch and hold an empty spot, then tap Add a Control.",
            "Search for Hearth and pick Light or switch, Garage door, Door lock, Scene, Thermostat or Thermostat preset.",
        ]),
        ("Siri & Shortcuts", "mic.fill", .pink, [
            "In Shortcuts, tap Library, then Hearth, for its ready-made shortcuts. Tap one to run it.",
            "For its actions, tap +, then Editor, and search for Hearth.",
            "Siri understands \u{201C}Open the garage in Hearth\u{201D} and \u{201C}Turn off the Kitchen lights with Hearth\u{201D}.",
        ]),
        ("Focus Filter", "moon.fill", .purple, [
            "On an iPhone, open Settings, then Focus, and pick a Focus such as Sleep.",
            "Tap Add Filter, then Hearth, and choose a page.",
            "The simulator has no Focus settings. In Shortcuts, search the actions for Set Hearth Focus Filter to see it.",
        ]),
    ]

    // MARK: Live Activities

    private func garage() async {
        guard case .demo(let demo) = store.backend, let door = store.snapshot?.devices.first(where: \.isGarage) else { return sample("garage") }
        demo.move(door.id, "opening")
        await store.refresh()
        try? await Task.sleep(for: .seconds(4))
        demo.move(door.id, "open")
        await store.refresh()
    }

    private func fan() async {
        guard case .demo(let demo) = store.backend, let thermostat = store.snapshot?.devices.first(where: { $0.kind == "thermostat" }) else { return sample("fan") }
        demo.runFan(thermostat.id, until: Date().addingTimeInterval(15 * 60))
        await store.refresh()
    }

    private func doorbell() async {
        guard store.isDemo else { return sample("doorbell") }
        await DemoCameras.ring(store)
    }

    private func timer() async {
        _ = try? await store.perform("saveWidgetItem", "timer", JSONValue(HouseTimer.quick(5, label: "Tea")))
    }

    private func sample(_ name: String) {
        #if DEBUG
        LiveActivityCenter().sample(name)
        #endif
    }

    // MARK: Notifications

    private func send(_ kind: TestNotification) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else {
            note = "Notifications are off for Hearth. Turn them on in the Settings app."
            return
        }
        guard let snapshot = store.snapshot else { return }
        let content = kind.content(snapshot)
        if let camera = content.userInfo["cameraId"] as? String, let data = await still(camera, snapshot), let attachment = UNNotificationAttachment.snapshot(data) {
            content.attachments = [attachment]
        }
        let request = UNNotificationRequest(identifier: kind.rawValue, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false))
        do {
            try await center.add(request)
            note = "The \(kind.title.lowercased()) notification arrives in five seconds. Touch and hold it for its actions."
        } catch {
            note = error.localizedDescription
        }
    }

    private func still(_ camera: String, _ snapshot: HomeSnapshot) async -> Data? {
        switch store.backend {
        case .demo: return DemoCameras.samples[camera].flatMap { UIImage(named: $0) }?.jpegData(compressionQuality: 0.85)
        case .server(let client):
            guard let source = CameraSource(notifying: camera, in: snapshot) else { return nil }
            return try? await client.download(source.snapshotPath)
        }
    }
}

/// A notification as the server would send it, named from this home's own garage, doorbell and cameras.
private enum TestNotification: String, CaseIterable, Identifiable {
    case garage, doorbell, camera

    var id: String { rawValue }

    var title: String {
        switch self {
        case .garage: "Garage"
        case .doorbell: "Doorbell"
        case .camera: "Camera"
        }
    }

    var detail: String {
        switch self {
        case .garage: "Left open, with Open and View camera"
        case .doorbell: "Someone at the door, time sensitive"
        case .camera: "Motion, with View camera"
        }
    }

    var symbol: String {
        switch self {
        case .garage: "door.garage.open"
        case .doorbell: "bell.badge"
        case .camera: "video"
        }
    }

    func content(_ snapshot: HomeSnapshot) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        let cameras = snapshot.devices.filter { $0.kind == "camera" }.map { ($0.id, $0.name) } + snapshot.cameras.map { ($0.id, $0.name) }
        let door = snapshot.devices.first(where: \.isGarage)
        let bell = snapshot.devices.first { if case .event(let e) = $0 { e.eventClass == "doorbell" } else { false } }
        var info: [String: String] = [:]
        switch self {
        case .garage:
            content.title = door?.name ?? "Garage door"
            content.body = "Left open for 10 minutes."
            info["deviceId"] = door?.id
            info["cameraId"] = cameras.last?.0
        case .doorbell:
            content.title = bell?.name ?? "Doorbell"
            content.body = "Someone is at the door."
            content.interruptionLevel = .timeSensitive
            info["deviceId"] = bell?.id
            if case .event(let e)? = bell { info["cameraId"] = e.camera ?? cameras.first?.0 }
        case .camera:
            content.title = cameras.last?.1 ?? "Camera"
            content.body = "Motion was seen."
            info["cameraId"] = cameras.last?.0
        }
        content.categoryIdentifier = rawValue
        content.sound = .default
        content.userInfo = info
        return content
    }
}

private extension Device {
    var isGarage: Bool { if case .cover(let e) = self { e.coverClass == "garage" } else { false } }
}

/// A row that starts something, with its chip pulsing while it runs.
private struct ExtraRow: View {
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    let action: () async -> Void
    @State private var busy = false

    var body: some View {
        Button {
            Haptics.tap()
            busy = true
            Task {
                await action()
                busy = false
            }
        } label: {
            Label { TwoLine(title: title, detail: detail).foregroundStyle(.primary) } icon: {
                SettingsChip(symbol: symbol, color: tint).symbolEffect(.pulse, isActive: busy)
            }
        }
        .disabled(busy)
    }
}
