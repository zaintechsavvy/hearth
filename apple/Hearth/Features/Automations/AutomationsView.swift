import SwiftUI

/// Rules that run the home on their own, and the scenes they and the dashboard can run, as rows on the settings backdrop.
struct AutomationsView: View {
    @Environment(HomeStore.self) private var store
    @State private var listing: AutomationList?
    @State private var error: String?
    @State private var editing: Automation?
    @State private var scene: SceneDraft?
    @State private var failure: String?

    private var devices: [Device] { (store.snapshot?.devices ?? []).filter { !$0.isHomeKit } }
    private var scenes: [HearthScene] { store.snapshot?.scenes ?? [] }

    var body: some View {
        GlassForm {
            rules
            if listing != nil { scenesSection }
        }
        .listSectionSpacing(Space.l)
        .calmChange(listing?.automations.map(\.id))
        .calmChange(scenes.map(\.id))
        .refreshes { await load() }
        .task(id: store.changes) { await load() }
        .sheet(item: $editing) { rule in
            AutomationEditor(rule: rule, location: listing?.location, sun: listing?.sun).environment(store)
        }
        .sheet(item: $scene) { draft in
            SceneEditor(scene: draft.scene).environment(store)
        }
        .alert("Could not do that", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(failure ?? "") }
        .onAppear {
            guard let launch = UserDefaults.standard.string(forKey: "automation"), editing == nil else { return }
            Task {
                await load()
                if launch == "scene" { scene = SceneDraft(scene: scenes.first) } else if launch == "new-scene" { scene = SceneDraft(scene: nil) } else {
                    editing = launch == "new" ? Self.blank : listing?.automations.first { $0.id == launch }
                }
            }
        }
    }

    static let blank = Automation(id: "", name: "New Automation", enabled: true, trigger: .time(), actions: [Automation.Action(type: "notify", title: "Good morning", body: "")])

    @ViewBuilder private var rules: some View {
        Section {
            if let error, listing == nil {
                Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
            } else if let listing {
                ForEach(listing.automations) { rule in
                    AutomationRow(rule: rule, when: AutomationOptions.when(rule, devices: devices), open: { editing = rule }, act: act)
                }
            } else {
                SkeletonRows(count: 3, icon: false)
            }
            AddRow(title: "New Automation") { editing = Self.blank }.accessibilityIdentifier("newAutomation")
        } header: {
            GlassHeader("Automations")
        } footer: {
            if listing?.automations.isEmpty == true { GlassFooter("An automation runs on its own, such as the porch light at sunset.") }
        }
    }

    private var scenesSection: some View {
        Section {
            ForEach(scenes) { item in
                let count = Set(item.actions.map(\.deviceId)).count
                Button { scene = SceneDraft(scene: item) } label: {
                    LabeledContent {
                        Text(count == 1 ? "1 device" : "\(count) devices").foregroundStyle(.secondary)
                    } label: {
                        Label(item.name, systemImage: TileIcons.symbol(item.icon ?? "clapperboard"))
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(.primary)
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { scene = SceneDraft(scene: item) }
                    Button("Delete", systemImage: "trash", role: .destructive) { Haptics.tap(); act("deleteScene", [.string(item.id)]) }
                }
            }
            AddRow(title: "New Scene") { scene = SceneDraft(scene: nil) }.accessibilityIdentifier("newScene")
        } header: {
            GlassHeader("Scenes")
        } footer: {
            if scenes.isEmpty { GlassFooter("A scene sets several things at once, such as every light off for the night.") }
        }
    }

    private func load() async {
        do {
            let next = try await store.automations()
            listing = next
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func act(_ name: String, _ args: [JSONValue]) {
        Task {
            do {
                if args.count == 1 { try await store.perform(name, args[0]) } else { try await store.perform(name, args[0], args[1]) }
            } catch {
                Haptics.error()
                failure = error.localizedDescription
                await load()
            }
        }
    }
}

struct SceneDraft: Identifiable {
    var scene: HearthScene?
    var id: String { scene?.id ?? "new" }
}

/// An automation as its name, when it starts or how long it is snoozed, and its switch. The rest lives in its editor.
private struct AutomationRow: View {
    let rule: Automation
    let when: String
    let open: () -> Void
    let act: (String, [JSONValue]) -> Void
    @State private var enabled: Bool
    @ScaledMetric(relativeTo: .body) private var column = 28.0

    init(rule: Automation, when: String, open: @escaping () -> Void, act: @escaping (String, [JSONValue]) -> Void) {
        self.rule = rule
        self.when = when
        self.open = open
        self.act = act
        _enabled = State(initialValue: rule.enabled)
    }

    private var symbol: String {
        switch rule.trigger.type {
        case "time": "clock"
        case "sun": rule.trigger.event == "sunrise" ? "sunrise" : "sunset"
        default: "sensor"
        }
    }

    private var snoozed: Date? { rule.enabled ? rule.snoozedUntil.flatMap(ISO8601.parse).flatMap { $0 > Date() ? $0 : nil } : nil }

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: column).accessibilityHidden(true)
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.name).lineLimit(1)
                    Group {
                        if let snoozed { Text("Snoozed until \(Self.words(snoozed))").foregroundStyle(Color.activityWarning) } else { Text(when).foregroundStyle(.secondary) }
                    }
                    .font(.subheadline)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            .accessibilityLabel(rule.name)
            .accessibilityValue(snoozed.map { "Snoozed until \(Self.words($0))" } ?? when)
            .contextMenu {
                Button("Run Now", systemImage: "play") { Haptics.tap(); act("runAutomation", [.string(rule.id)]) }
                if rule.enabled {
                    Section {
                        Button("Snooze for 1 Hour", systemImage: "moon.zzz") { snooze(Date().addingTimeInterval(3600)) }
                        Button("Snooze for 4 Hours", systemImage: "moon.zzz") { snooze(Date().addingTimeInterval(4 * 3600)) }
                        Button("Snooze Until Tomorrow", systemImage: "sunrise") { snooze(Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)) }
                        if snoozed != nil { Button("Resume Now", systemImage: "play.circle") { act("snoozeAutomation", [.string(rule.id), .null]) } }
                    }
                }
            }
            Toggle(isOn: $enabled) {}
                .toggleStyle(SystemSwitch())
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel(rule.name)
        }
        .padding(.vertical, Space.xxs)
        .opacity(enabled ? 1 : 0.55)
        .onChange(of: enabled) { _, value in
            guard value != rule.enabled else { return }
            act("setAutomationEnabled", [.string(rule.id), .bool(value)])
        }
        .onChange(of: rule.enabled) { _, value in enabled = value }
    }

    static func words(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? date.formatted(date: .omitted, time: .shortened) : date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    private func snooze(_ until: Date) {
        Haptics.tap()
        act("snoozeAutomation", [.string(rule.id), .string(ISO8601.string(until))])
    }
}
