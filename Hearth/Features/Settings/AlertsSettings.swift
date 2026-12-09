import SwiftUI

/// What the home sends alerts about: the doorbell, leaks and smoke, jammed locks, doors left open, timers, and doses.
struct AlertsSettings: View {
    @Environment(SettingsModel.self) private var model
    @State private var openMinutes: Double?

    var body: some View {
        SettingsPage(title: "Alerts", description: "Notifications on this phone or tablet, even when Hearth is closed.") {
            SettingsPanel {
                if let alerts = model.settings?.alerts {
                    PanelRow(icon: "bell.badge", title: "Send an alert when", meta: "Alerts arrive on the phones and browsers where they are turned on.")
                    StackedRow {
                        toggle("Someone rings the doorbell", \.doorbell, alerts)
                        toggle("A leak or smoke is detected", \.safety, alerts)
                        toggle("A lock jams", \.locks, alerts)
                        toggle("A timer finishes", \.timers, alerts)
                        toggle("A medication dose is due", \.medications, alerts)
                        let minutes = openMinutes ?? Double(alerts.openMinutes)
                        SettingsSlider(title: "A door, gate, or garage is left open", value: minutes == 0 ? "Never" : "After \(Int(minutes)) min",
                                       amount: Binding(get: { minutes }, set: { openMinutes = $0 }), range: 0...60, step: 5) {
                            guard let openMinutes else { return }
                            var next = alerts
                            next.openMinutes = Int(openMinutes)
                            save(next)
                        }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            SettingsError()
        }
    }

    private func toggle(_ title: String, _ key: WritableKeyPath<HomeSettings.Alerts, Bool>, _ alerts: HomeSettings.Alerts) -> some View {
        SettingsToggle(title: title, isOn: Binding(get: { alerts[keyPath: key] }, set: { var next = alerts; next[keyPath: key] = $0; save(next) }))
    }

    private func save(_ alerts: HomeSettings.Alerts) {
        guard let data = try? JSONEncoder().encode(alerts), let body = try? JSONDecoder().decode([String: JSONValue].self, from: data) else { return }
        Task {
            await model.send("alerts", "PUT", body) { $0.alerts = alerts }
            openMinutes = nil
        }
    }
}
