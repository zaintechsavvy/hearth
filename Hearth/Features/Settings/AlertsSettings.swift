import SwiftUI

/// What the home sends alerts about: the doorbell, leaks and smoke, jammed locks, doors left open, timers, and doses.
struct AlertsSettings: View {
    @Environment(SettingsModel.self) private var model
    @State private var openMinutes: Double?

    var body: some View {
        Form {
            if let alerts = model.settings?.alerts {
                Section {
                    toggle("Someone rings the doorbell", \.doorbell, alerts)
                    toggle("A leak or smoke is detected", \.safety, alerts)
                    toggle("A lock jams", \.locks, alerts)
                    toggle("A timer finishes", \.timers, alerts)
                    toggle("A medication dose is due", \.medications, alerts)
                } header: {
                    Text("Send an alert when")
                }
                Section {
                    let minutes = openMinutes ?? Double(alerts.openMinutes)
                    LabeledContent("A door, gate, or garage is left open", value: minutes == 0 ? "Never" : "After \(Int(minutes)) min")
                    Slider(value: Binding(get: { minutes }, set: { openMinutes = $0 }), in: 0...60, step: 5) { editing in
                        guard !editing, let openMinutes else { return }
                        var next = alerts
                        next.openMinutes = Int(openMinutes)
                        save(next)
                    }
                } footer: {
                    Text("Alerts arrive on the phones and browsers where they are turned on in Hearth on the web, even when Hearth is closed.")
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            SettingsError()
        }
        .navigationTitle("Alerts")
    }

    private func toggle(_ title: String, _ key: WritableKeyPath<HomeSettings.Alerts, Bool>, _ alerts: HomeSettings.Alerts) -> some View {
        Toggle(title, isOn: Binding(get: { alerts[keyPath: key] }, set: { var next = alerts; next[keyPath: key] = $0; save(next) }))
    }

    private func save(_ alerts: HomeSettings.Alerts) {
        guard let data = try? JSONEncoder().encode(alerts), let body = try? JSONDecoder().decode([String: JSONValue].self, from: data) else { return }
        Task {
            await model.send("alerts", "PUT", body) { $0.alerts = alerts }
            openMinutes = nil
        }
    }
}
