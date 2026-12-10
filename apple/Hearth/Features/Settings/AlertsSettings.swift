import SwiftUI

/// What the home sends notifications about: the doorbell, leaks and smoke, jammed locks, doors left open, timers, and doses.
struct AlertsSettings: View {
    @Environment(SettingsModel.self) private var model

    private static let toggles: [(String, String, WritableKeyPath<HomeSettings.Alerts, Bool>)] = [
        ("Doorbell", "bell", \.doorbell), ("Leaks & Smoke", "drop", \.safety), ("Jammed Locks", "lock", \.locks), ("Timers", "timer", \.timers), ("Medications", "pills", \.medications),
    ]

    var body: some View {
        GlassForm {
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
    }

    private func save(_ alerts: HomeSettings.Alerts) {
        Task { await model.send("alerts", "PUT", jsonBody(alerts)) { $0.alerts = alerts } }
    }
}
