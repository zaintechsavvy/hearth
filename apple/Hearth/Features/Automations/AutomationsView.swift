import SwiftUI

/// Rules that run the home on their own, the ideas not tried yet, and the scenes they and the dashboard can run.
struct AutomationsView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var listing: AutomationList?
    @State private var error: String?
    @State private var editing: Automation?
    @State private var scene: SceneDraft?
    @State private var allIdeas = false
    @State private var failure: String?

    private var devices: [Device] { store.snapshot?.devices ?? [] }
    private var scenes: [HearthScene] { store.snapshot?.scenes ?? [] }
    private var ideas: [AutomationOptions.Idea] {
        let names = Set(listing?.automations.map(\.name) ?? [])
        return AutomationOptions.ideas(devices).filter { !names.contains($0.rule.name) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center) {
                        PageHeader(title: "Automations", subtitle: "Rules that run your home on their own")
                        Button { editing = Self.blank } label: { Label("New", systemImage: "plus").font(.subheadline.weight(.medium)) }
                            .buttonStyle(.glass)
                            .accessibilityLabel("New automation")
                    }
                    rules
                    if listing != nil, !ideas.isEmpty { ideasSection }
                    scenesSection
                    if let location = listing?.location { locationRow(location) }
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
            .task(id: store.changes) { await load() }
            .sheet(item: $editing) { rule in
                AutomationEditor(rule: rule, hasLocation: listing?.location != nil).environment(store)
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
                    editing = launch == "new" ? Self.blank : listing?.automations.first { $0.id == launch } ?? ideas.first { $0.id == launch }?.rule
                    if launch == "scene" { scene = SceneDraft(scene: scenes.first) }
                }
            }
        }
    }

    static let blank = Automation(id: "", name: "New automation", enabled: true, trigger: .time(), actions: [Automation.Action(type: "notify", title: "Good morning", body: "")])

    @ViewBuilder private var rules: some View {
        if let error, listing == nil {
            ContentUnavailableView("Automations are unavailable", systemImage: "exclamationmark.triangle", description: Text(error)).padding(.top, 60)
        } else if let listing, listing.automations.isEmpty {
            ContentUnavailableView("No automations yet", systemImage: "point.3.filled.connected.trianglepath.dotted", description: Text("Pick an idea below, or build one from scratch."))
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
                .glassEffect(.regular, in: .rect(cornerRadius: Tiles.radius))
        } else if let listing {
            Panel {
                ForEach(listing.automations) { rule in
                    AutomationRow(rule: rule, summary: AutomationOptions.summary(rule, devices: devices, scenes: scenes), open: { editing = rule }, act: act)
                    if rule.id != listing.automations.last?.id { Divider().padding(.leading, 70) }
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 100)
        }
    }

    private var ideasSection: some View {
        let shown = allIdeas || listing?.automations.isEmpty == true ? ideas : Array(ideas.prefix(3))
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Ideas")
            Panel {
                ForEach(shown) { idea in
                    Button { editing = idea.rule } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(idea.title).font(.body.weight(.medium))
                                Text(idea.description).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus").foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if idea.id != shown.last?.id { Divider().padding(.leading, 16) }
                }
            }
            if shown.count < ideas.count {
                Button("More ideas") { withAnimation(Tiles.spring) { allIdeas = true } }.buttonStyle(.glass).controlSize(.small)
            }
        }
        .padding(.top, 10)
    }

    private var scenesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle("Scenes")
                Spacer()
                Button { scene = SceneDraft(scene: nil) } label: { Label("New scene", systemImage: "plus").font(.subheadline.weight(.medium)) }
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
            if scenes.isEmpty {
                Text("A scene sets several things at once, such as every light off for the night.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.regular, in: .rect(cornerRadius: Tiles.radius))
            } else {
                Panel {
                    ForEach(scenes) { item in
                        let count = Set(item.actions.map(\.deviceId)).count
                        Button { scene = SceneDraft(scene: item) } label: {
                            HStack(spacing: 14) {
                                Image(systemName: TileIcons.symbol(item.icon ?? "clapperboard"))
                                    .font(.system(size: 17))
                                    .frame(width: 40, height: 40)
                                    .background(Circle().fill(Color.tile("violet").opacity(0.16)))
                                    .foregroundStyle(Color.tile("violet"))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.body.weight(.medium))
                                    Text(count == 1 ? "1 device" : "\(count) devices").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        if item.id != scenes.last?.id { Divider().padding(.leading, 70) }
                    }
                }
            }
        }
        .padding(.top, 10)
    }

    private func locationRow(_ location: HomeLocation) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "mappin.and.ellipse")
            Text(location.name)
            if let sun = listing?.sun, let rise = ISO8601.parse(sun.sunrise), let set = ISO8601.parse(sun.sunset) {
                Label(rise.formatted(date: .omitted, time: .shortened), systemImage: "sunrise").padding(.leading, 6)
                Label(set.formatted(date: .omitted, time: .shortened), systemImage: "sunset")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .padding(.top, 6)
    }

    private func load() async {
        do {
            let next = try await store.automations()
            withAnimation(Tiles.spring) { listing = next }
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

private struct AutomationRow: View {
    let rule: Automation
    let summary: String
    let open: () -> Void
    let act: (String, [JSONValue]) -> Void
    @State private var enabled: Bool

    init(rule: Automation, summary: String, open: @escaping () -> Void, act: @escaping (String, [JSONValue]) -> Void) {
        self.rule = rule
        self.summary = summary
        self.open = open
        self.act = act
        _enabled = State(initialValue: rule.enabled)
    }

    private var snoozed: Date? { rule.snoozedUntil.flatMap(ISO8601.parse).flatMap { $0 > Date() ? $0 : nil } }
    private var meta: String {
        if rule.enabled, let snoozed {
            let words = Calendar.current.isDateInToday(snoozed) ? snoozed.formatted(date: .omitted, time: .shortened) : snoozed.formatted(.dateTime.weekday(.abbreviated).hour().minute())
            return "Snoozed until \(words)"
        }
        guard let last = rule.lastRun.flatMap(ISO8601.parse) else { return "Has not run yet" }
        return "Last ran \(last.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 14) {
                    Image(systemName: symbol)
                        .font(.system(size: 17))
                        .foregroundStyle(enabled ? Color.primary : .secondary)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.primary.opacity(0.07)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(rule.name).font(.body.weight(.medium))
                        Text(summary).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Text(meta).font(.caption).foregroundStyle(snoozed != nil && rule.enabled ? Color.tile("orange") : .secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Menu {
                Button("Run now", systemImage: "play") { Haptics.tap(); act("runAutomation", [.string(rule.id)]) }
                if rule.enabled {
                    Section {
                        Button("Snooze for 1 hour", systemImage: "moon.zzz") { snooze(Date().addingTimeInterval(3600)) }
                        Button("Snooze for 4 hours", systemImage: "moon.zzz") { snooze(Date().addingTimeInterval(4 * 3600)) }
                        Button("Snooze until tomorrow", systemImage: "sunrise") { snooze(Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)) }
                        if snoozed != nil { Button("Resume now", systemImage: "play.circle") { act("snoozeAutomation", [.string(rule.id), .null]) } }
                    }
                }
            } label: {
                Image(systemName: "ellipsis").font(.body.weight(.medium)).frame(width: 30, height: 30).contentShape(.circle)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("More for \(rule.name)")
            Toggle(rule.name, isOn: $enabled).labelsHidden().tint(Color.tile("green"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .opacity(enabled && snoozed == nil ? 1 : 0.72)
        .onChange(of: enabled) { _, value in
            guard value != rule.enabled else { return }
            Haptics.tick()
            act("setAutomationEnabled", [.string(rule.id), .bool(value)])
        }
        .onChange(of: rule.enabled) { _, value in enabled = value }
    }

    private var symbol: String {
        switch rule.trigger.type {
        case "time": "clock"
        case "sun": rule.trigger.event == "sunrise" ? "sunrise" : "sunset"
        default: "sensor"
        }
    }

    private func snooze(_ until: Date) {
        Haptics.tap()
        act("snoozeAutomation", [.string(rule.id), .string(ISO8601.string(until))])
    }
}

/// A rounded glass panel holding rows, like the web's list panels.
private struct Panel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity)
            .glassEffect(.regular, in: .rect(cornerRadius: Tiles.radius))
    }
}

private struct SectionTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.headline.weight(.medium)).padding(.horizontal, 4).onBackground()
    }
}
