import SwiftUI

/// Rules that run the home on their own, the ideas not tried yet, and the scenes they and the dashboard can run.
struct AutomationsView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var listing: AutomationList?
    @State private var error: String?
    @State private var editing: Automation?
    @State private var scene: SceneDraft?
    @State private var showingIdeas = false
    @State private var picked: Automation?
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
                VStack(alignment: .leading, spacing: Space.xl) {
                    HStack(alignment: .center) {
                        PageHeader(title: "Automations", subtitle: "")
                        Button("New automation", systemImage: "plus") { editing = Self.blank }
                            .labelStyle(.iconOnly)
                            .font(.title3)
                            .frame(width: 48, height: 48)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .onBackground()
                            .accessibilityIdentifier("newAutomation")
                    }
                    rules
                    if listing != nil {
                        if !ideas.isEmpty { ideasSection.transition(Motion.arrive) }
                        scenesSection
                    }
                }
                .frame(maxWidth: 680)
                .padding(.top, Space.l)
                .padding(.horizontal, Space.m)
                .padding(.bottom, Space.xl)
                .frame(maxWidth: .infinity)
                .animation(Motion.gentle, value: listing == nil)
            }
            .background { Wallpaper(background: app.background, photo: app.photo) }
            .navigationTitle("Automations")
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await load() }
            .task(id: store.changes) { await load() }
            .sheet(item: $editing) { rule in
                AutomationEditor(rule: rule, location: listing?.location, sun: listing?.sun).environment(store)
            }
            .sheet(isPresented: $showingIdeas, onDismiss: { editing = picked; picked = nil }) {
                IdeasSheet(ideas: ideas) { picked = $0.rule; showingIdeas = false }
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
            ContentUnavailableView("Automations are unavailable", systemImage: "exclamationmark.triangle", description: Text(error)).padding(.top, Space.xxl).onBackground().transition(Motion.arrive)
        } else if let listing, listing.automations.isEmpty {
            ContentUnavailableView("No automations yet", systemImage: "point.3.filled.connected.trianglepath.dotted", description: Text("Pick an idea below, or build one from scratch."))
                .padding(.vertical, Space.l)
                .frame(maxWidth: .infinity)
                .panel()
                .transition(Motion.arrive)
        } else if let listing {
            Panel {
                ForEach(listing.automations) { rule in
                    AutomationRow(rule: rule, when: AutomationOptions.when(rule, devices: devices), open: { editing = rule }, act: act)
                    if rule.id != listing.automations.last?.id { Divider().padding(.leading, Space.m) }
                }
            }
            .transition(Motion.arrive)
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.top, Space.xxl).transition(.opacity)
        }
    }

    /// With no automations yet the ideas lead; otherwise they wait behind one quiet row.
    @ViewBuilder private var ideasSection: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            SectionTitle("Ideas")
            if listing?.automations.isEmpty == true {
                Panel {
                    ForEach(ideas) { idea in
                        IdeaRow(idea: idea) { editing = idea.rule }
                        if idea.id != ideas.last?.id { Divider().padding(.leading, Space.m) }
                    }
                }
            } else {
                Button { showingIdeas = true } label: {
                    ListRow(title: "Browse ideas", detail: ideas.count == 1 ? "1 ready for this home" : "\(ideas.count) ready for this home")
                }
                .buttonStyle(.plain)
                .panel()
                .accessibilityIdentifier("automationIdeas")
            }
        }
    }

    private var scenesSection: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("Scenes")
                Spacer()
                Button("New scene") { scene = SceneDraft(scene: nil) }.font(.subheadline).onBackground()
            }
            if scenes.isEmpty {
                Text("A scene sets several things at once, such as every light off for the night.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .panel()
            } else {
                Panel {
                    ForEach(scenes) { item in
                        let count = Set(item.actions.map(\.deviceId)).count
                        Button { scene = SceneDraft(scene: item) } label: {
                            ListRow(title: item.name, detail: count == 1 ? "1 device" : "\(count) devices")
                        }
                        .buttonStyle(.plain)
                        if item.id != scenes.last?.id { Divider().padding(.leading, Space.m) }
                    }
                }
            }
        }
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

/// An automation as a title, when it starts or how long it is snoozed, and its switch. The rest lives in its editor.
private struct AutomationRow: View {
    let rule: Automation
    let when: String
    let open: () -> Void
    let act: (String, [JSONValue]) -> Void
    @State private var enabled: Bool

    init(rule: Automation, when: String, open: @escaping () -> Void, act: @escaping (String, [JSONValue]) -> Void) {
        self.rule = rule
        self.when = when
        self.open = open
        self.act = act
        _enabled = State(initialValue: rule.enabled)
    }

    private var snoozed: Date? { rule.enabled ? rule.snoozedUntil.flatMap(ISO8601.parse).flatMap { $0 > Date() ? $0 : nil } : nil }

    var body: some View {
        HStack(spacing: Space.s) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.name).font(.body.weight(.medium)).lineLimit(1)
                    if let snoozed {
                        Text("Snoozed until \(AutomationRow.words(snoozed))").font(.subheadline).foregroundStyle(Color.activityWarning).lineLimit(1)
                    } else {
                        Text(when).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Run now", systemImage: "play") { Haptics.tap(); act("runAutomation", [.string(rule.id)]) }
                if rule.enabled {
                    Section {
                        Button("Snooze for 1 hour", systemImage: "moon.zzz") { snooze(Date().addingTimeInterval(3600)) }
                        Button("Snooze for 4 hours", systemImage: "moon.zzz") { snooze(Date().addingTimeInterval(4 * 3600)) }
                        Button("Snooze until tomorrow", systemImage: "sunrise") { snooze(Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)) }
                        if snoozed != nil { Button("Resume now", systemImage: "play.circle") { act("snoozeAutomation", [.string(rule.id), .null]) } }
                    }
                }
            }
            Toggle(isOn: $enabled) {}
                .fixedSize()
                .accessibilityLabel(rule.name)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .frame(minHeight: 64)
        .opacity(enabled ? 1 : 0.6)
        .onChange(of: enabled) { _, value in
            guard value != rule.enabled else { return }
            Haptics.tick()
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

/// A title, one short line under it, and a chevron.
private struct ListRow: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: Space.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).lineLimit(1)
                Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .frame(minHeight: 64)
        .contentShape(.rect)
    }
}

private struct IdeaRow: View {
    let idea: AutomationOptions.Idea
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            HStack(spacing: Space.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(idea.title).font(.body.weight(.medium))
                    Text(idea.description).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "plus.circle").font(.title3).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .frame(minHeight: 64)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// The ready-made rules this home's devices suit; picking one opens it in the editor to adjust and create.
private struct IdeasSheet: View {
    let ideas: [AutomationOptions.Idea]
    let pick: (AutomationOptions.Idea) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(ideas) { idea in
                        IdeaRow(idea: idea) { pick(idea) }
                        if idea.id != ideas.last?.id { Divider().padding(.leading, Space.m) }
                    }
                }
                .background(.primary.opacity(0.05), in: Radius.card())
                .padding(Space.l)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Ideas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A panel holding rows, like the web's list panels.
private struct Panel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity)
            .panel()
    }
}

private struct SectionTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.subheadline.weight(.semibold)).padding(.horizontal, Space.xxs).onBackground().accessibilityAddTraits(.isHeader)
    }
}
