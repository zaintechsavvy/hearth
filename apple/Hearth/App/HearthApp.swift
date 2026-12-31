import SwiftUI

@main
struct HearthApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app = AppModel()
    @AppStorage(Accent.key) private var accent = Accent.neutral

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(accent.color)
                .toggleStyle(SystemSwitch())
                .modifier(PadTextSize())
        }
    }
}

/// An iPad is read from further away than a phone, so it sets text, and what is scaled with it, one size larger than chosen.
/// Tiles are laid out to their cells and keep the chosen size from `chosenTypeSize`.
private struct PadTextSize: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        let sizes = DynamicTypeSize.allCases
        let index = sizes.firstIndex(of: size) ?? 0
        content
            .dynamicTypeSize(UIDevice.current.userInterfaceIdiom == .pad ? sizes[min(index + 1, sizes.count - 1)] : size)
            .environment(\.chosenTypeSize, size)
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var phase
    @State private var splashVisible = true
    @State private var launchComplete = false

    /// Onboarding, a saved home and a recoverable error are all ready to display.
    private var launchReady: Bool {
        guard let store = app.store, !app.serverLost else { return true }
        return store.loaded || store.loadError != nil
    }

    var body: some View {
        Group {
            if let store = app.store, !app.serverLost {
                MainTabs()
                    .doorbellCalls()
                    .wallMode()
                    .environment(store)
                    .task(id: ObjectIdentifier(store)) { store.start() }
                    .extensionBridge(store)
                    .id(ObjectIdentifier(store))
            } else {
                OnboardingView(lost: app.serverLost)
                    .id(app.serverLost)
            }
        }
        // Render the dashboard in its usual theme behind the system-colored splash.
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(!splashVisible)
        .accessibilityHidden(splashVisible)
        .animation(.smooth, value: app.store.map(ObjectIdentifier.init))
        .animation(.smooth, value: app.serverLost)
        .onOpenURL { url in if url.scheme == "hearth", let link = HearthLink(url.absoluteString) { app.open(link) } }
        .alert(app.joinOutcome?.joined == true ? "Joined" : "Couldn't join", isPresented: Binding { app.joinOutcome != nil } set: { if !$0 { app.joinOutcome = nil } }) {
            Button("OK") {}
        } message: {
            Text(app.joinOutcome?.message ?? "")
        }
        .overlay {
            if splashVisible {
                HearthSplashView(ready: launchReady) { fade in
                    withAnimation(fade, completionCriteria: .removed) {
                        splashVisible = false
                    } completion: {
                        launchComplete = true
                    }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        // Switch the window (including sheets) only after the light launch artwork is gone.
        .preferredColorScheme(launchComplete ? .dark : nil)
        .task {
            for await _ in NotificationCenter.default.notifications(named: ServerRoute.changed).map({ _ in true }) {
                guard !Task.isCancelled else { break }
                await app.store?.networkChanged()
            }
        }
        .onChange(of: phase) { _, phase in
            guard let store = app.store else { return }
            switch phase {
            case .active:
                BackgroundGrace.end()
                Task { await store.wake(); await app.loadBackground() }
            case .background: BackgroundGrace.begin(store)
            default: break
            }
        }
    }
}

enum AppTab: Hashable {
    case home, activity, settings, ask

    /// The `-tab` launch argument, so a screenshot run or a UI test can start on any tab. `-tab automations` and `-automation`
    /// start on Settings, which opens Automations.
    init(launch defaults: UserDefaults) {
        switch defaults.string(forKey: "tab") {
        case "activity": self = .activity
        case "settings", "automations": self = .settings
        default:
            self = defaults.string(forKey: "automation") != nil ? .settings : .home
        }
    }

    /// Ask Hearth sits apart from the other tabs: iOS 27's prominent tab, or the search tab before it.
    static var askRole: TabRole {
        if #available(iOS 27.0, *) { .prominent } else { .search }
    }
}

/// Home, Activity and Settings: a bar at the bottom on iPhone and at the top on iPad. Ask Hearth opens over the current
/// place rather than becoming one: from a tab set apart on iPhone, and from a glass button in the corner on iPad. Pages and
/// rooms are places within Home, and Automations live in Settings.
struct MainTabs: View {
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @State private var tab = AppTab.home
    @State private var launched = false
    @State private var room: String?
    @State private var welcoming = false
    @State private var editing = false
    @State private var safeTop: CGFloat = 0
    @State private var asking = false
    @State private var assistant: OnDeviceAssistant?
    @State private var rests = 0

    private var bar: Visibility { wall.settings.enabled || pad ? .hidden : .automatic }
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var padAsk: (() -> Void)? { asking ? nil : { openAsk() } }

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: AppTab.home) { ask(HomeView().toolbarVisibility(editing || welcoming ? .hidden : bar, for: .tabBar)) } label: { Label("Home", systemImage: "house") }
            Tab(value: AppTab.activity) { ask(place(ActivityView())).id(rests) } label: { Label("Activity", systemImage: "waveform.path.ecg") }
            Tab(value: AppTab.settings) { ask(place(SettingsView())).id(rests) } label: { Label("Settings", systemImage: "gearshape") }
            if !pad { Tab("Ask Hearth", systemImage: "apple.intelligence", value: AppTab.ask, role: AppTab.askRole) { Color.clear } }
        }
        .tabViewStyle(.tabBarOnly)
        .tabBarMinimizeBehavior(.never)
        .music(store, shown: tab == .home && !welcoming && !editing && !wall.settings.enabled)
        .overlay(alignment: .topTrailing) {
            if wall.settings.enabled { WallCorner(tab: $tab, room: $room, safeTop: safeTop, ask: openAsk) }
        }
        .overlay(alignment: .bottomTrailing) {
            let places = pad && !wall.settings.enabled && !editing && !(tab == .home && welcoming)
            ZStack {
                if places { PadTabBar(tab: $tab, ask: padAsk).transition(.opacity) }
            }
            .padding(Space.l)
            .animation(Motion.fade, value: places)
        }
        .onChange(of: tab) { old, new in
            guard new == .ask else { if old != .ask { asking = false }; return }
            tab = old
            if asking { asking = false } else { openAsk() }
        }
        .onChange(of: wall.resting) { _, resting in if resting { Task { await homeWhileDark() } } }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeTop = $0 }
        .environment(\.showActivity, EnvironmentAction { _ in tab = .activity })
        .environment(\.homeRoom, $room)
        .environment(\.homeWelcoming, $welcoming)
        .environment(\.homeEditing, $editing)
        .task(id: store.loaded) {
            guard store.loaded, !launched else { return }
            launched = true
            try? await Task.sleep(for: .milliseconds(300))
            tab = AppTab(launch: .standard)
            if UserDefaults.standard.bool(forKey: "ask") { openAsk() }
        }
    }

    /// Waking always lands on Home: once the resting screen is dark, the other places go back to their roots unseen.
    private func homeWhileDark() async {
        try? await Task.sleep(for: .seconds(WallMotion.dark))
        guard wall.resting else { return }
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) {
            tab = .home
            rests += 1
        }
    }

    private func openAsk() {
        if assistant == nil { assistant = OnDeviceAssistant(store: store) }
        asking = true
    }

    /// Ask Hearth inside the place's own content, so the tab bar stays shown and usable below it.
    private func ask(_ content: some View) -> some View {
        content.overlay {
            if asking, let assistant { AssistantSheet(local: assistant) { asking = false } }
        }
    }

    /// On a wall tablet the other places start below the corner menu; Home lays its greeting out beside it instead.
    private func place(_ content: some View) -> some View {
        content
            .toolbarVisibility(bar, for: .tabBar)
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: wall.settings.enabled ? WallCorner.size + WallCorner.gap : 0) }
    }
}

extension EnvironmentValues {
    @Entry var homeRoom: Binding<String?> = .constant(nil)
    @Entry var homeWelcoming: Binding<Bool> = .constant(false)
    @Entry var homeEditing: Binding<Bool> = .constant(false)
    @Entry var chosenTypeSize = DynamicTypeSize.large
}
