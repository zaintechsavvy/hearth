import SwiftUI

/// The first run once signed in, shown once per account on this Hearth: a name when the account has none, the home's
/// connections, how to reach it away from home unless an address was typed in, on iPad whether it hangs on a wall, and a template once there are devices to fill one. It lands on Home
/// with a fade and one light tap. `-welcome YES` runs it over any home, and `-welcome name|home|appleHome|away|wall|template`
/// opens one step.
struct SetupView: View {
    enum Step: String { case name, home, appleHome, away, wall, template }

    var onDone: () -> Void = {}
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wallController
    @State private var step: Step?
    @State private var history: [Step] = []
    @State private var forward = true
    @State private var wall = false

    private static let order: [Step] = [.name, .home, .away, .wall, .template]

    var body: some View {
        ZStack {
            Group {
                switch step {
                case .name?: NameStep(back: back) { advance() }
                case .home?: HomeStep(back: back, appleHome: { go(.appleHome) }) { advance() }
                case .appleHome?: AppleHomePrimer(back: { pop() }) { pop() }
                case .away?: AwayStep(back: back) { advance() }
                case .wall?: WallStep(wall: $wall, back: back) { advance() }
                case .template?: TemplateStep(back: back) { advance() }
                case nil: EmptyView()
                }
            }
            .transition(.onboarding(forward: forward))
        }
        .environment(\.veiled, true)
        .environment(\.onboardingProgress, progress)
        .task(id: store.snapshot != nil) {
            guard step == nil else { return }
            let first = UserDefaults.standard.string(forKey: "welcome").flatMap(Step.init) ?? next(after: nil)
            guard first == .name || store.snapshot != nil else { return }
            step = first
        }
    }

    /// The current step among those this run shows, the Apple Home primer counting as part of the home step.
    private var progress: OnboardingProgress? {
        guard let step else { return nil }
        let current = step == .appleHome ? .home : step
        let steps = Self.order.filter { $0 == current || history.contains($0) || needed($0) }
        return steps.firstIndex(of: current).map { OnboardingProgress(index: $0, count: steps.count) }
    }

    private var back: (() -> Void)? { history.isEmpty ? nil : { pop() } }

    /// The step after `current` in the first run's order, skipping those this account, device or home has no need for.
    private func next(after current: Step?) -> Step? {
        let start = current.flatMap { Self.order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        return Self.order[start...].first { needed($0) }
    }

    private func needed(_ step: Step) -> Bool {
        switch step {
        case .name: app.arrival == .created || app.account != nil && !app.named
        case .home: true
        case .appleHome: false
        case .away: app.awayOffered != nil && (app.away.isEmpty || app.awayFound)
        case .wall: UIDevice.current.userInterfaceIdiom == .pad
        case .template: store.snapshot.map { !$0.devices.isEmpty && $0.pages.first?.layout.isEmpty != false } == true
        }
    }

    private func advance() {
        guard let step else { return finish() }
        Task {
            if step == .home { await app.checkAway() }
            guard self.step == step else { return }
            guard let next = next(after: step) else { return finish() }
            go(next)
        }
    }

    private func go(_ next: Step) {
        if let step { history.append(step) }
        forward = true
        withAnimation(.onboardingStep) { step = next }
    }

    private func pop() {
        guard let previous = history.popLast() else { return }
        forward = false
        withAnimation(.onboardingStep) { step = previous }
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
    @State private var chosen: LayoutTemplate.ID?
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        OnboardingPage(
            symbol: .system("square.grid.2x2"),
            title: "Start from a template",
            subtitle: "Filled with your devices, to change as you like.",
            back: back,
            wide: true,
            primary: OnboardingAction(title: busy ? "Applying" : "Use template", id: "templateUse", enabled: chosen != nil && !busy, action: apply),
            secondary: OnboardingAction(title: "Start with an empty page", id: "templateEmpty", enabled: !busy, action: done)
        ) {
            if let error {
                OnboardingNote(error, error: true)
            } else if let templates, let snapshot = store.snapshot {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s, alignment: .top), count: sizeClass == .regular ? 2 : 1), spacing: Space.s) {
                    ForEach(templates) { template in
                        TemplateCard(template: template, snapshot: snapshot, selected: chosen == template.id) {
                            Haptics.tick()
                            withAnimation(Motion.fade) { chosen = template.id }
                        }
                        .disabled(busy)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .task {
            do {
                let templates = try await store.templates()
                self.templates = templates
                chosen = templates.first(where: \.usable)?.id
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func apply() {
        guard let template = templates?.first(where: { $0.id == chosen }), let page = store.snapshot?.pages.first, let devices = store.snapshot?.devices else { return }
        busy = true
        Haptics.tap()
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
