import SwiftUI

/// The first run once signed in, one step at a time: connecting Home Assistant when the home has no connection, then a
/// template when the dashboard is empty. `-welcome YES` starts it over any home, `-welcome template` on the template step.
struct SetupView: View {
    enum Step { case connect, template }

    var onDone: () -> Void = {}
    @Environment(HomeStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 32)), removal: .opacity.combined(with: .offset(x: -32))))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Space.xl)
        .animation(.smooth(duration: 0.45), value: step)
        .task {
            guard step == nil else { return }
            model = model ?? SettingsModel(store: store)
            let launch = UserDefaults.standard.string(forKey: "welcome")
            let connect = launch != "template" && (launch == "YES" || store.snapshot?.integrations.isEmpty != false)
            steps = (connect ? [.connect] : []) + (launch == "template" || layoutEmpty ? [.template] : [])
            step = steps.first ?? .connect
        }
    }

    private var layoutEmpty: Bool { store.snapshot?.pages.first?.layout.isEmpty != false }

    private func finish(_ done: Step) {
        if done == .connect, layoutEmpty {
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

/// Home Assistant's address and a long-lived token, checked as Add Connection checks them, or the demo home instead.
private struct ConnectStep: View {
    let model: SettingsModel?
    let done: () -> Void
    @State private var url = ""
    @State private var token = ""
    @State private var busy: String?
    @State private var error: String?
    @State private var others = false

    var body: some View {
        SetupCard(title: "Connect Home Assistant", detail: "Hearth shows and controls the devices Home Assistant already knows.") {
            VStack(alignment: .leading, spacing: 14) {
                field("Address") {
                    TextField("", text: $url, prompt: Text("http://homeassistant.local:8123"))
                        .keyboardType(.URL)
                        .textContentType(.URL)
                }
                field("Access token") {
                    SecureField("", text: $token)
                        .submitLabel(.go)
                        .onSubmit(connect)
                }
                Text("Make a long-lived token in Home Assistant under your profile, then Security.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.red).transition(.opacity)
            }
            VStack(spacing: 10) {
                Button(action: connect) {
                    Text(busy == "connect" ? "Connecting" : "Connect")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color(uiColor: .systemBackground))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(Color(uiColor: .label)))
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .opacity(url.isEmpty || token.isEmpty ? 0.4 : 1)
                .disabled(busy != nil || url.isEmpty || token.isEmpty)
                Button(action: demo) {
                    Text(busy == "demo" ? "Opening the demo" : "Explore the demo")
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .disabled(busy != nil)
                .accessibilityIdentifier("setupDemo")
                Button("Matter or another connection") { others = true }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
        .animation(Motion.fade, value: error)
        .sheet(isPresented: $others) {
            if let model { AddConnectionSheet { done() }.environment(model) }
        }
    }

    private func field(_ title: String, @ViewBuilder input: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium))
            input()
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel(title)
                .fieldBox()
        }
    }

    private func connect() {
        guard let model, busy == nil else { return }
        let url = url.trimmingCharacters(in: .whitespaces), token = token.trimmingCharacters(in: .whitespaces)
        if let problem = Connection.problem(kind: "home-assistant", url: url, token: token) { error = problem; Haptics.error(); return }
        if model.demo { error = "The demo home cannot reach your devices. Sign in to your own Hearth to connect them."; return }
        send(["kind": .string("home-assistant"), "name": .string("Home Assistant"), "url": .string(url), "token": .string(token)], busy: "connect")
    }

    /// Adds the server's demo home, which fills an empty dashboard itself; the demo home on the device is one already.
    private func demo() {
        guard let model else { return }
        if model.demo { return done() }
        send(["kind": .string("demo"), "name": .string("Demo home")], busy: "demo")
    }

    private func send(_ body: [String: JSONValue], busy kind: String) {
        guard let model else { return }
        busy = kind
        error = nil
        Task {
            let added = await model.send("integrations", "POST", body)
            busy = nil
            if added != nil { done() } else { error = model.error; model.error = nil }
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
