import SwiftUI

/// The first run once signed in: a short guide to connecting the home when it has no connection, with a template a tap
/// away, or the templates alone once a connection leaves the dashboard empty. `-welcome YES` starts the guide over any
/// home, `-welcome template` the templates.
struct SetupView: View {
    enum Step { case guide, template }

    var onDone: () -> Void = {}
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var step: Step?
    @State private var guided = false
    @State private var model: SettingsModel?

    var body: some View {
        ZStack {
            switch step {
            case .guide?: GuideStep(model: model, template: { step = .template }) { finish() }.centred(sizeClass == .regular).transition(.opacity)
            case .template?: TemplateStep { if guided { step = .guide } else { finish() } }.transition(.opacity)
            case nil: EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Space.xl)
        .environment(\.veiled, true)
        .animation(.smooth(duration: 0.45), value: step)
        .task {
            guard step == nil else { return }
            model = model ?? SettingsModel(store: store)
            let launch = UserDefaults.standard.string(forKey: "welcome")
            guided = launch == "YES" || launch != "template" && store.snapshot?.integrations.isEmpty != false
            step = guided ? .guide : .template
        }
    }

    private func finish() {
        Haptics.success()
        onDone()
    }
}

private extension View {
    /// Centres a short step a little above the middle of the screen, where an iPad leaves it otherwise stranded at the top.
    @ViewBuilder func centred(_ on: Bool) -> some View {
        if on { containerRelativeFrame(.vertical) { length, _ in length * 0.8 } } else { self }
    }
}

/// One step's glass card: a title, a line on what it is for, and the step itself.
private struct SetupCard<Content: View>: View {
    let title: String
    let detail: String
    var width: CGFloat = 480
    @ViewBuilder var content: Content
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let regular = sizeClass == .regular
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title.weight(.medium)).accessibilityAddTraits(.isHeader)
                Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            content
        }
        .dynamicTypeSize(regular ? .xLarge ... .accessibility5 : .xSmall ... .accessibility5)
        .padding(regular ? Space.xl : Space.l)
        .frame(maxWidth: regular ? width * 1.2 : width, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.large))
    }
}

/// The few things that set up a home, each a line with the button that does it, ticked once done. Any can be skipped.
private struct GuideStep: View {
    let model: SettingsModel?
    let template: () -> Void
    let done: () -> Void
    @Environment(HomeStore.self) private var store
    @State private var open: SettingsSection?

    private var connected: Bool { store.snapshot?.integrations.isEmpty == false }
    private var appleHome: Bool { HomeKitDevices.shared.enabled }
    private var laidOut: Bool { store.snapshot?.pages.first?.layout.isEmpty == false }

    var body: some View {
        SetupCard(title: "Connect your home", detail: "Three steps to get started. Skip any you don't need.") {
            VStack(spacing: Space.m) {
                row(1, "Connect Home Assistant or a Matter server", button: "Connect", done: connected, id: "setupConnections") { open = .connections }
                row(2, "Add Apple Home devices, if you have any", button: "Add", done: appleHome, id: "setupAppleHome") { open = .appleHome }
                row(3, "Pick a starting template", button: "Choose", done: laidOut, id: "setupTemplate", action: template)
            }
            Button { Haptics.tap(); done() } label: {
                Text(connected ? "Done" : "Skip for now").font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier("setupSkip")
        }
        .sheet(item: $open) { section in
            if let model {
                NavigationStack {
                    SettingsDetail(section: section)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { open = nil } } }
                }
                .environment(model)
                .task { await model.load() }
            }
        }
    }

    private func row(_ number: Int, _ line: String, button: String, done: Bool, id: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: Space.s) {
            ZStack {
                Circle().fill(done ? Color(uiColor: .label) : Color.primary.opacity(0.08))
                if done {
                    Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Color(uiColor: .systemBackground)).transition(.opacity)
                } else {
                    Text("\(number)").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).transition(.opacity)
                }
            }
            .frame(width: 28, height: 28)
            .animation(.smooth(duration: 0.3), value: done)
            Text(line).font(.subheadline).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Button(button) { Haptics.tap(); action() }
                .font(.subheadline.weight(.medium))
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier(id)
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue(done ? "Done" : "")
    }
}

/// The server's templates, each filled with this home's devices, or an empty page to build by hand.
private struct TemplateStep: View {
    let done: () -> Void
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var templates: [LayoutTemplate]?
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        SetupCard(title: "Start from a template", detail: "Each one is filled with your own devices. You can change anything after.", width: 640) {
            if let error {
                Label(error, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.red)
            } else if let templates, let snapshot = store.snapshot {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: sizeClass == .regular ? 2 : 1), spacing: 12) {
                    ForEach(templates) { template in
                        TemplateCard(template: template, snapshot: snapshot) { apply(template) }.disabled(busy)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
            Button("Start with an empty page", action: done)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .disabled(busy)
        }
        .task {
            do { templates = try await store.templates() } catch { self.error = error.localizedDescription }
        }
    }

    private func apply(_ template: LayoutTemplate) {
        guard let page = store.snapshot?.pages.first, let devices = store.snapshot?.devices else { return }
        busy = true
        Haptics.tick()
        Task {
            do {
                try await store.saveLayout(pageId: page.id, tiles: DashboardLayout.resolve(template.tiles, devices: devices))
                done()
            } catch {
                self.error = error.localizedDescription
                busy = false
            }
        }
    }
}
