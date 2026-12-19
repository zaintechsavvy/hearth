import SwiftUI

/// Rules that run the home on their own, as cards with their switches, and the scenes they and the dashboard can run, as
/// tiles, the way the Home app shows both.
struct AutomationsView: View {
    @Environment(HomeStore.self) private var store
    @State private var listing: AutomationList?
    @State private var error: String?
    @State private var editing: Automation?
    @State private var scene: SceneDraft?
    @State private var deleting: HearthScene?
    @State private var failure: String?

    private var devices: [Device] { (store.snapshot?.devices ?? []).filter { !$0.isHomeKit } }
    private var scenes: [HearthScene] { store.snapshot?.scenes ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                rules
                if listing != nil { scenesSection }
            }
            .padding(.top, Space.xs)
        }
        .glassBackdrop()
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
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { item in
            Button("Delete", role: .destructive) { Haptics.tap(); act("deleteScene", [.string(item.id)]) }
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

    static let blank = Automation(id: "", name: "", enabled: true, trigger: .time(), actions: [])

    @ViewBuilder private var rules: some View {
        Group {
            GlassHeader("Automations").padding(.horizontal, Space.xxs)
            VStack(spacing: Space.xs) {
                if let error, listing == nil {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(Space.m).panel()
                } else if let listing {
                    ForEach(listing.automations) { rule in
                        AutomationCard(rule: rule, devices: devices, when: AutomationOptions.when(rule, devices: devices), open: { editing = rule }, act: act)
                    }
                } else {
                    SkeletonRows(count: 3, icon: false).padding(.horizontal, Space.m).panel()
                }
                NewTile(title: "New Automation") { editing = Self.blank }.accessibilityIdentifier("newAutomation")
            }
            if listing?.automations.isEmpty == true { GlassFooter("An automation runs on its own, such as the porch light at sunset.").padding(.horizontal, Space.xxs) }
        }
    }

    private var scenesSection: some View {
        Group {
            GlassHeader("Scenes").padding(.horizontal, Space.xxs)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: Space.xs)], spacing: Space.xs) {
                ForEach(scenes) { item in
                    SceneCard(scene: item) { scene = SceneDraft(scene: item) }
                        .contextMenu {
                            Button("Run", systemImage: "play") { run(item) }
                            Button("Edit", systemImage: "pencil") { scene = SceneDraft(scene: item) }
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = item }
                        }
                }
                NewTile(title: "New Scene") { scene = SceneDraft(scene: nil) }.accessibilityIdentifier("newScene")
            }
            if scenes.isEmpty { GlassFooter("A scene sets several things at once, such as every light off for the night.").padding(.horizontal, Space.xxs) }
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

    private func run(_ item: HearthScene) {
        Haptics.tap()
        Task {
            do {
                let result = try await store.run(item)
                if result.failed.isEmpty { Haptics.success() } else { failure = "\(ListFormatter.localizedString(byJoining: result.failed.map(\.name))) did not respond." }
            } catch {
                Haptics.error()
                failure = error.localizedDescription
            }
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

/// A symbol on a small coloured square, as Home marks what starts an automation.
struct AutomationBadge: View {
    let symbol: String
    let color: Color
    var muted = false
    @ScaledMetric(relativeTo: .body) private var size = 36.0

    init(symbol: String, color: Color, muted: Bool = false) {
        self.symbol = symbol
        self.color = color
        self.muted = muted
    }

    /// What starts a rule: a clock, the sun, a sensor or button noticing something, or a device someone controls.
    init(trigger: Automation.Trigger, devices: [Device], muted: Bool = false) {
        let style = Self.style(trigger, devices: devices)
        self.init(symbol: style.symbol, color: .tile(style.color), muted: muted)
    }

    /// A rule's own icon and colour where it has them, its trigger's otherwise.
    init(rule: Automation, devices: [Device], muted: Bool = false) {
        let style = Self.style(rule.trigger, devices: devices)
        self.init(symbol: rule.icon.map(TileIcons.symbol) ?? style.symbol, color: .tile(rule.color ?? style.color), muted: muted)
    }

    /// The symbol and colour a trigger's badge wears.
    static func style(_ trigger: Automation.Trigger, devices: [Device]) -> (symbol: String, color: String) {
        switch trigger.type {
        case "time": return ("clock", "orange")
        case "sun": return (trigger.event == "sunrise" ? "sunrise" : "sunset", "amber")
        default:
            let sensed = devices.first { $0.id == trigger.deviceId }.map(Self.senses) ?? false
            return (sensed ? "sensor" : "lightswitch.on", sensed ? "teal" : "blue")
        }
    }

    /// Whether a device notices things rather than being controlled, as Home splits what starts an automation.
    nonisolated static func senses(_ device: Device) -> Bool {
        switch device {
        case .binarySensor, .sensor, .event, .thermostat: true
        default: false
        }
    }

    var body: some View {
        Image(systemName: symbol)
            .symbolVariant(.fill)
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(muted ? Color.secondary : .white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(muted ? AnyShapeStyle(SettingsInk.well) : AnyShapeStyle(color.gradient)))
            .accessibilityHidden(true)
    }
}

/// An automation as a card: what starts it, its name over when it runs or how long it is snoozed, and its switch.
private struct AutomationCard: View {
    let rule: Automation
    let devices: [Device]
    let when: String
    let open: () -> Void
    let act: (String, [JSONValue]) -> Void
    @State private var enabled: Bool

    init(rule: Automation, devices: [Device], when: String, open: @escaping () -> Void, act: @escaping (String, [JSONValue]) -> Void) {
        self.rule = rule
        self.devices = devices
        self.when = when
        self.open = open
        self.act = act
        _enabled = State(initialValue: rule.enabled)
    }

    private var snoozed: Date? { rule.enabled ? rule.snoozedUntil.flatMap(ISO8601.parse).flatMap { $0 > Date() ? $0 : nil } : nil }

    var body: some View {
        HStack(spacing: Space.s) {
            Button(action: open) {
                HStack(spacing: Space.s) {
                    AutomationBadge(rule: rule, devices: devices, muted: !enabled)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.name).font(.body.weight(.medium)).lineLimit(1)
                        Group {
                            if let snoozed { Text("Snoozed until \(Self.words(snoozed))").foregroundStyle(Color.activityWarning) } else { Text(when).foregroundStyle(.secondary) }
                        }
                        .font(.subheadline)
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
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
        .padding(.horizontal, Space.s)
        .padding(.vertical, Space.s)
        .tileSurface(.rest, radius: Radius.row)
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

/// A scene as a tile, its icon and name over how many devices it sets, which opens its editor.
private struct SceneCard: View {
    let scene: HearthScene
    let open: () -> Void

    var body: some View {
        let count = Set(scene.actions.map(\.deviceId)).count
        Button(action: open) {
            HStack(spacing: Space.s) {
                IconStyleMark(symbol: TileIcons.symbol(scene.icon ?? HearthScene.defaultIcon), color: scene.color ?? HearthScene.defaultColor, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(scene.name).font(.subheadline.weight(.medium)).lineLimit(2)
                    Text(count == 1 ? "1 device" : "\(count) devices").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Space.s)
            .frame(height: 64)
            .tileSurface(.rest, radius: Radius.row)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(scene.name)
        .accessibilityValue(count == 1 ? "1 device" : "\(count) devices")
        .accessibilityAddTraits(.isButton)
    }
}

/// The tile that adds an automation or a scene, a dashed outline beside the real ones.
private struct NewTile: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary.opacity(0.7))
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(Radius.card(Radius.row).strokeBorder(Color.primary.opacity(0.22), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                .contentShape(Radius.card(Radius.row))
        }
        .buttonStyle(PressStyle())
    }
}
