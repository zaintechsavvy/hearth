import SwiftUI

/// The home's automations: what starts each one, and when it last ran. They are made and changed on the web for now.
struct AutomationsView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var automations: [Automation]?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    PageHeader(title: "Automations", subtitle: "Things your home does on its own")
                    if let error, automations == nil {
                        ContentUnavailableView("Automations are unavailable", systemImage: "exclamationmark.triangle", description: Text(error)).padding(.top, 80)
                    } else if let automations, automations.isEmpty {
                        ContentUnavailableView("No automations yet", systemImage: "point.3.filled.connected.trianglepath.dotted", description: Text("Make one in Hearth on the web, such as the porch light at sunset.")).padding(.top, 80)
                    } else if automations == nil {
                        ProgressView().padding(.top, 120)
                    }
                    ForEach(automations ?? []) { automation in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: symbol(automation.trigger))
                                .font(.system(size: 17))
                                .foregroundStyle(automation.enabled ? Color.primary : .secondary)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color.primary.opacity(0.07)))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(automation.name).font(.body.weight(.medium))
                                Text(summary(automation)).font(.subheadline).foregroundStyle(.secondary)
                                if let last = automation.lastRun.flatMap(ISO8601.parse) {
                                    Text("Last ran \(RelativeTime.string(last))").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(automation.enabled ? "On" : "Off")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(automation.enabled ? Color.primary : .secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.primary.opacity(automation.enabled ? 0.1 : 0.05)))
                        }
                        .padding(16)
                        .glassEffect(.regular, in: .rect(cornerRadius: Tiles.radius))
                        .opacity(automation.enabled ? 1 : 0.7)
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .background { Wallpaper(background: app.background, photo: app.photo) }
            .navigationTitle("Automations")
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func load() async {
        do {
            let list = try await store.automations()
            withAnimation(Tiles.spring) { automations = list }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func symbol(_ trigger: Automation.Trigger) -> String {
        switch trigger.type {
        case "time": "clock"
        case "sun": trigger.event == "sunrise" ? "sunrise" : "sunset"
        default: "sensor"
        }
    }

    private func summary(_ automation: Automation) -> String {
        let trigger = automation.trigger
        let things = automation.actions.count == 1 ? "1 thing" : "\(automation.actions.count) things"
        switch trigger.type {
        case "time":
            return "At \(clock(trigger.at ?? "00:00"))\(days(trigger.days)), does \(things)"
        case "sun":
            let offset = trigger.offset ?? 0
            let when = offset == 0 ? "At \(trigger.event ?? "sunset")" : "\(abs(offset)) min \(offset < 0 ? "before" : "after") \(trigger.event ?? "sunset")"
            return "\(when)\(days(trigger.days)), does \(things)"
        default:
            let name = store.snapshot?.device(trigger.deviceId)?.name ?? "A device"
            let state = trigger.match.map { match in match.value.map { "\(match.is) \(Temperature.format($0))" } ?? match.is } ?? "changes"
            let held = (trigger.forMinutes ?? 0) > 0 ? " for \(trigger.forMinutes ?? 0) min" : ""
            return "When \(name) is \(state)\(held), does \(things)"
        }
    }

    private func clock(_ text: String) -> String {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, let date = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date()) else { return text }
        return date.formatted(date: .omitted, time: .shortened)
    }

    private func days(_ days: [Int]?) -> String {
        guard let days, !days.isEmpty, days.count < 7 else { return "" }
        if Set(days) == [1, 2, 3, 4, 5] { return " on weekdays" }
        if Set(days) == [0, 6] { return " on weekends" }
        let names = Calendar.current.shortWeekdaySymbols
        return " on " + days.sorted().map { names[$0 % 7] }.joined(separator: ", ")
    }
}
