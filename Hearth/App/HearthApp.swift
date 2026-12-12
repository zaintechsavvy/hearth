import SwiftUI

@main
struct HearthApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app = AppModel()
    @AppStorage("theme") private var theme = ThemePreference.system
    @AppStorage(Accent.key) private var accent = Accent.neutral

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .preferredColorScheme(theme.scheme)
                .tint(accent.color)
                .toggleStyle(SystemSwitch())
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if let store = app.store {
                MainTabs()
                    .doorbellCalls()
                    .wallMode()
                    .environment(store)
                    .task(id: ObjectIdentifier(store)) { store.start() }
                    .extensionBridge(store)
            } else {
                OnboardingView()
            }
        }
        .animation(.smooth, value: app.store.map(ObjectIdentifier.init))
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

/// Home, Activity and Settings: a bar at the bottom on iPhone and at the top on iPad, with Ask Hearth set apart as the
/// search tab, which opens Ask Hearth over the current place rather than becoming one. Rooms stay on Home as its room filter,
/// and Automations live in Settings.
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
    @Environment(\.horizontalSizeClass) private var size

    private var bar: Visibility { wall.settings.enabled ? .hidden : .automatic }

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: AppTab.home) { HomeView().toolbarVisibility(editing || welcoming ? .hidden : bar, for: .tabBar) } label: { Label("Home", systemImage: "house") }
            Tab(value: AppTab.activity) { place(ActivityView()) } label: { Label("Activity", systemImage: "waveform.path.ecg") }
            Tab(value: AppTab.settings) { place(SettingsView()) } label: { Label("Settings", systemImage: "gearshape") }
            Tab("Ask Hearth", systemImage: "sparkles", value: AppTab.ask, role: AppTab.askRole) { Color.clear }
        }
        .tabViewStyle(.tabBarOnly)
        .tabBarMinimizeBehavior(.onScrollDown)
        .music(store, shown: tab == .home && !welcoming && !editing && !wall.settings.enabled)
        .overlay(alignment: .topTrailing) {
            if wall.settings.enabled { WallCorner(tab: $tab, room: $room, safeTop: safeTop) }
        }
        .onChange(of: tab) { old, new in
            guard new == .ask else { return }
            tab = old
            asking = true
        }
        .sheet(isPresented: $asking) { AssistantSheet().environment(store) }
        .overlay {
            if asking, size == .regular { Color.black.opacity(0.2).ignoresSafeArea().allowsHitTesting(false).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: asking)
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
            asking = UserDefaults.standard.bool(forKey: "ask")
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
}
