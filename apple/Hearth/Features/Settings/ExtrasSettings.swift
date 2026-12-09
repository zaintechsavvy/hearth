import ActivityKit
import SwiftUI
import UserNotifications

/// Starts every Live Activity, sends each kind of notification, and says where to add the widgets, controls, Siri phrases
/// and Focus filter, so all of them can be tried in the demo home or the simulator.
struct ExtrasSettings: View {
    @Environment(HomeStore.self) private var store
    @State private var note: String?

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    var body: some View {
        SettingsPage(title: "Try the extras", description: "Live Activities, notifications, widgets, controls and Siri, all with this home.") {
            SettingsPanel {
                StackedRow(title: "Live Activities", meta: "Shown on the Lock Screen and in the Dynamic Island.") {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ExtraButton(title: "Garage", detail: "Opens, then offers Close", symbol: "door.garage.open", tint: .orange) { await garage() }
                        ExtraButton(title: "Fan timer", detail: "Runs for 15 minutes", symbol: "fan", tint: .teal) { await fan() }
                        ExtraButton(title: "Doorbell", detail: "Rings the front door", symbol: "bell.and.waves.left.and.right", tint: .pink) { await doorbell() }
                        ExtraButton(title: "Timer", detail: "A 5 minute tea timer", symbol: "timer", tint: .orange) { await timer() }
                    }
                    Button("End all", systemImage: "xmark.circle") { LiveActivityCenter.endAll() }
                        .buttonStyle(.settings(.ghost, small: true))
                }
                StackedRow(title: "Notifications", meta: "Each arrives in five seconds, with the camera's snapshot and its actions. Lock the screen to see it there.") {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(TestNotification.allCases) { kind in
                            ExtraButton(title: kind.title, detail: kind.detail, symbol: kind.symbol, tint: .blue) { await send(kind) }
                        }
                    }
                    if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            SettingsPanel {
                ForEach(Self.guides, id: \.title) { guide in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: guide.symbol).font(.system(size: 18, weight: .light)).foregroundStyle(.secondary).frame(width: 22).padding(.top, 2)
                        RowText(title: guide.title, meta: guide.steps)
                    }
                    .rowInsets()
                }
            }
        }
    }

    private static let guides: [(title: String, symbol: String, steps: String)] = [
        ("Home Screen and StandBy widgets", "square.grid.2x2",
         "On the Home Screen, touch and hold an empty spot, tap Edit at the top left, then Add Widget. Search for Hearth and add any of its ten widgets, then touch and hold one and tap Edit Widget to choose what it shows. StandBy shows the small ones on an iPhone charging on its side."),
        ("Lock Screen widgets", "lock.rectangle",
         "Lock with Device, Lock (⌘L) and wake with ⇧⌘H. Touch and hold the Lock Screen, tap Customize, tap Add Widgets under the clock, then Hearth, and tap Device, Garage or gate, Door lock, Thermostat or Camera."),
        ("Control Center", "switch.2",
         "Drag down from the top right corner, touch and hold an empty spot, then tap Add a Control. Search for Hearth and pick Light or switch, Garage door, Door lock or Scene."),
        ("Siri and Shortcuts", "mic",
         "In Shortcuts, tap Library, then Hearth, for its ready-made shortcuts; tap one to run it. For its actions, tap +, then Editor, and search for Hearth. Siri understands \"Open the garage in Hearth\" and \"Turn off the Kitchen lights with Hearth\"."),
        ("Focus filter", "moon",
         "On an iPhone, open Settings, then Focus, pick a Focus such as Sleep, tap Add Filter, then Hearth, and choose a page. The simulator has no Focus settings; in Shortcuts, search the actions for Set Hearth Focus Filter to see it."),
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
            note = "Notifications are off for Hearth. Turn them on in Settings, Notifications, Hearth."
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
            note = "The \(kind.title.lowercased()) notification arrives in five seconds. Touch and hold it, or pull it down, for its actions."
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

/// A tile with a tinted symbol over its name and what it does, busy while its action runs.
private struct ExtraButton: View {
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    let action: () async -> Void
    @State private var busy = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button {
            Haptics.tap()
            busy = true
            Task {
                await action()
                busy = false
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(tint.opacity(0.16)))
                    .symbolEffect(.pulse, isActive: busy)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(shape.fill(scheme == .dark ? Color.white.opacity(0.08) : .white.opacity(0.85)))
            .overlay(shape.strokeBorder(Color.primary.opacity(scheme == .dark ? 0.12 : 0.1)))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}
