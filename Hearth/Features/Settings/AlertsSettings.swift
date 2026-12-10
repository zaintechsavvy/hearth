import SwiftUI

/// What the home sends notifications about: the doorbell, leaks and smoke, jammed locks, doors left open, timers, and doses.
struct AlertsSettings: View {
    @Environment(SettingsModel.self) private var model

    private static let toggles: [(String, WritableKeyPath<HomeSettings.Alerts, Bool>)] = [
        ("Doorbell", \.doorbell), ("Leaks & Smoke", \.safety), ("Jammed Locks", \.locks), ("Timers", \.timers), ("Medications", \.medications),
    ]

    var body: some View {
        Form {
            if let alerts = model.settings?.alerts {
                Section {
                    ForEach(Self.toggles, id: \.0) { title, key in
                        Toggle(title, isOn: Binding(get: { alerts[keyPath: key] }, set: { var next = alerts; next[keyPath: key] = $0; save(next) }))
                    }
                } footer: {
                    Text("Sent to every phone and browser with notifications on, even when Hearth is closed.")
                }
                Section {
                    Picker("Door Left Open", selection: Binding(get: { alerts.openMinutes }, set: { var next = alerts; next.openMinutes = $0; save(next) })) {
                        ForEach(Array(Set([0, 5, 10, 15, 30, 60, alerts.openMinutes])).sorted(), id: \.self) { Text($0 == 0 ? "Never" : "After \($0) min").tag($0) }
                    }
                } footer: {
                    Text("Doors, gates and the garage.")
                }
                ErrorSection()
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .calmChange(model.settings)
    }

    private func save(_ alerts: HomeSettings.Alerts) {
        Task { await model.send("alerts", "PUT", jsonBody(alerts)) { $0.alerts = alerts } }
    }
}
