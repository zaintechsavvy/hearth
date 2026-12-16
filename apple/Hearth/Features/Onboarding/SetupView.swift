import SwiftUI

/// The first run once signed in, shown once per account on this Hearth: a name when the account has none, the home's
/// connections, on iPad whether it hangs on a wall, and a template once there are devices to fill one. It lands on Home
/// with a fade and one light tap. `-welcome YES` runs it over any home, and `-welcome name|home|appleHome|wall|template`
/// opens one step.
struct SetupView: View {
    enum Step: String { case name, home, appleHome, wall, template }

    var onDone: () -> Void = {}
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wallController
    @State private var step: Step?
    @State private var history: [Step] = []
    @State private var wall = false

    var body: some View {
        ZStack {
            switch step {
            case .name?: NameStep { advance() }.transition(.opacity)
            case .home?: HomeStep(back: back, appleHome: { go(.appleHome) }) { advance() }.transition(.opacity)
            case .appleHome?: AppleHomePrimer(back: { pop() }) { pop() }.transition(.opacity)
            case .wall?: WallStep(wall: $wall, back: back) { advance() }.transition(.opacity)
            case .template?: TemplateStep(back: back) { advance() }.transition(.opacity)
            case nil: EmptyView()
            }
        }
        .environment(\.veiled, true)
        .task(id: store.snapshot != nil) {
            guard step == nil else { return }
            let first = UserDefaults.standard.string(forKey: "welcome").flatMap(Step.init) ?? next(after: nil)
            guard first == .name || store.snapshot != nil else { return }
            step = first
        }
    }

    private var back: (() -> Void)? { history.isEmpty ? nil : { pop() } }

    /// The step after `current` in the first run's order, skipping those this account, device or home has no need for.
    private func next(after current: Step?) -> Step? {
        let order: [Step] = [.name, .home, .wall, .template]
        let start = current.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        return order[start...].first { needed($0) }
    }

    private func needed(_ step: Step) -> Bool {
        switch step {
        case .name: app.arrival == .created || app.account != nil && !app.named
        case .home: true
        case .appleHome: false
        case .wall: UIDevice.current.userInterfaceIdiom == .pad
        case .template: store.snapshot.map { !$0.devices.isEmpty && $0.pages.first?.layout.isEmpty != false } == true
        }
    }

    private func advance() {
        guard let step, let next = next(after: step) else { return finish() }
        go(next)
    }

    private func go(_ next: Step) {
        if let step { history.append(step) }
        withAnimation(Motion.reduced(.smooth(duration: 0.4))) { step = next }
    }

    private func pop() {
        guard let previous = history.popLast() else { return }
        withAnimation(Motion.reduced(.smooth(duration: 0.4))) { step = previous }
    }

    private func finish() {
        if wall {
            var settings = wallController.settings
            settings.enabled = true
            settings.keepAwake = .always
            settings.dimAtNight = true
            withAnimation(WallMotion.wake) { wallController.settings = settings }
        }
        Haptics.tap()
        app.finishSetup()
        onDone()
    }
}

/// The server's templates, each filled with this home's devices, or an empty page to build by hand.
private struct TemplateStep: View {
    let back: (() -> Void)?
    let done: () -> Void
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var templates: [LayoutTemplate]?
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        OnboardingPage(back: back) {
        OnboardingCard(title: "Start from a template", detail: "Each one is filled with your own devices. You can change anything after.", width: 640) {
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
