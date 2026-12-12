import SwiftUI

/// The first run once signed in, one step at a time: pointing to Connections when the home has none, then a template once
/// a connection leaves the dashboard empty. `-welcome YES` starts it over any home, `-welcome template` on the template step.
struct SetupView: View {
    enum Step { case connect, template }

    var onDone: () -> Void = {}
    @Environment(HomeStore.self) private var store
    @State private var step: Step?
    @State private var steps: [Step] = []
    @State private var model: SettingsModel?

    var body: some View {
        VStack(spacing: Space.l) {
            if steps.count > 1, let step {
                HStack(spacing: 6) {
                    ForEach(steps, id: \.self) { Capsule().fill(.primary.opacity($0 == step ? 0.7 : 0.2)).frame(width: $0 == step ? 18 : 6, height: 6) }
                }
                .onBackground()
                .accessibilityElement()
                .accessibilityLabel("Step \((steps.firstIndex(of: step) ?? 0) + 1) of \(steps.count)")
            }
            Group {
                switch step {
                case .connect?: ConnectStep(model: model) { finish(.connect) }
                case .template?: TemplateStep { finish(.template) }
                case nil: EmptyView()
                }
            }
            .transition(.opacity)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Space.xl)
        .environment(\.veiled, true)
        .animation(.smooth(duration: 0.45), value: step)
        .task {
            guard step == nil else { return }
            model = model ?? SettingsModel(store: store)
            let launch = UserDefaults.standard.string(forKey: "welcome")
            let connect = launch != "template" && (launch == "YES" || store.snapshot?.integrations.isEmpty != false)
            steps = connect ? [.connect] : launch == "template" || layoutEmpty ? [.template] : []
            step = steps.first ?? .connect
        }
    }

    private var layoutEmpty: Bool { store.snapshot?.pages.first?.layout.isEmpty != false }

    private func finish(_ done: Step) {
        if done == .connect, store.snapshot?.integrations.isEmpty == false, layoutEmpty {
            if !steps.contains(.template) { steps.append(.template) }
            step = .template
        } else {
            Haptics.success()
            onDone()
        }
    }
}

/// One step's glass card: a title, a line on what it is for, and the step itself.
private struct SetupCard<Content: View>: View {
    let title: String
    let detail: String
    var width: CGFloat = 480
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            content
        }
        .padding(Space.l)
        .frame(maxWidth: width, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.large))
    }
}

/// Where connections live in Settings, with that page a tap away. Adding one there finishes the step.
private struct ConnectStep: View {
    let model: SettingsModel?
    let done: () -> Void
    @Environment(HomeStore.self) private var store
    @State private var open = false

    private var connected: Bool { store.snapshot?.integrations.isEmpty == false }

    var body: some View {
        SetupCard(title: "Connect your home", detail: "Hearth shows the devices Home Assistant or a Matter server already knows. Add yours in Settings, under Connections.") {
            VStack(spacing: 10) {
                Button { Haptics.tap(); open = true } label: { Text("Open Connections").onboardingButton() }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("setupConnections")
                Button { Haptics.tap(); done() } label: {
                    Text(connected ? "Done" : "Skip for now").font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("setupSkip")
            }
        }
        .sheet(isPresented: $open, onDismiss: { if connected { done() } }) {
            if let model {
                NavigationStack {
                    SettingsDetail(section: .connections)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { open = false } } }
                }
                .environment(model)
                .task { await model.load() }
            }
        }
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
