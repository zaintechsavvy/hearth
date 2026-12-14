import SwiftUI
import UserNotifications

/// What the home sends notifications about: the doorbell, leaks and smoke, jammed locks, doors left open, timers, and doses.
struct AlertsSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var permission: UNAuthorizationStatus?

    private static let toggles: [(String, String, WritableKeyPath<HomeSettings.Alerts, Bool>)] = [
        ("Doorbell", "bell", \.doorbell), ("Leaks & Smoke", "drop", \.safety), ("Jammed Locks", "lock", \.locks), ("Timers", "timer", \.timers), ("Medications", "pills", \.medications),
    ]

    var body: some View {
        GlassForm {
            if let permission, permission != .authorized {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(permission == .denied ? "Notifications are off" : "Get these on your Lock Screen")
                            Text(permission == .denied ? "Turn them on for Hearth in the Settings app." : "Hearth tells you when someone rings, a leak starts, or a door is left open.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "bell.badge")
                    }
                    Button(permission == .denied ? "Open Settings" : "Turn On Notifications", action: allow)
                }
            }
            if let alerts = model.settings?.alerts {
                Section {
                    ForEach(Self.toggles, id: \.0) { title, symbol, key in
                        Toggle(isOn: Binding(get: { alerts[keyPath: key] }, set: { var next = alerts; next[keyPath: key] = $0; save(next) })) { Label(title, systemImage: symbol) }
                    }
                } footer: {
                    GlassFooter("Sent to every phone and browser with notifications on.")
                }
                Section {
                    Picker(selection: Binding(get: { alerts.openMinutes }, set: { var next = alerts; next.openMinutes = $0; save(next) })) {
                        ForEach(Array(Set([0, 5, 10, 15, 30, 60, alerts.openMinutes])).sorted(), id: \.self) { Text($0 == 0 ? "Never" : "After \($0) min").tag($0) }
                    } label: {
                        Label("Door Left Open", systemImage: "door.left.hand.open")
                    }
                } footer: {
                    GlassFooter("Doors, gates and the garage.")
                }
                ErrorSection()
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .calmChange(model.settings)
        .calmChange(permission)
        .task(id: phase) { permission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
    }

    /// Asks only here, where the alerts are chosen; launch asks quietly, so alerts land in Notification Center until now.
    private func allow() {
        guard permission != .denied else {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            return
        }
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge, .criticalAlert])
            permission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        }
    }

    private func save(_ alerts: HomeSettings.Alerts) {
        Task { await model.send("alerts", "PUT", jsonBody(alerts)) { $0.alerts = alerts } }
    }
}
