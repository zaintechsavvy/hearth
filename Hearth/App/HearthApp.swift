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
                SignInView()
            }
        }
        .animation(.smooth, value: app.store.map(ObjectIdentifier.init))
        .onChange(of: phase) { _, phase in
            guard let store = app.store else { return }
            switch phase {
            case .active: Task { await store.wake(); await app.loadBackground() }
            case .background: store.stop()
            default: break
            }
        }
    }
}

enum AppTab: Hashable {
    case home, activity, automations, settings, search
    case room(String)

    /// The `-tab` launch argument, so a screenshot run or a UI test can start on any tab.
    init(launch: String?) {
        switch launch {
        case "activity": self = .activity
        case "automations": self = .automations
        case "settings": self = .settings
        case "search": self = .search
        default: self = .home
        }
    }
}

/// Liquid Glass tabs: a bar at the bottom on iPhone, and on iPad a top bar that opens into a sidebar holding the rooms.
struct MainTabs: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var tab = AppTab(launch: UserDefaults.standard.string(forKey: "tab"))

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: AppTab.home) { HomeView() } label: { outline("Home", "house") }
            Tab(value: AppTab.activity) { ActivityView() } label: { outline("Activity", "waveform.path.ecg") }
            Tab(value: AppTab.automations) { AutomationsView() } label: { outline("Automations", "arrow.triangle.branch") }
            Tab(value: AppTab.settings) { SettingsView() } label: { outline("Settings", "gearshape") }
            Tab(value: AppTab.search, role: .search) { SearchView() }
            if sizeClass == .regular, let rooms = store.snapshot?.rooms, !rooms.isEmpty {
                TabSection("Rooms") {
                    ForEach(rooms, id: \.self) { room in
                        Tab(room, systemImage: "square.split.bottomrightquarter", value: AppTab.room(room)) { HomeView(room: room) }
                            .defaultVisibility(.hidden, for: .tabBar)
                    }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .music(store)
        .environment(\.showActivity, EnvironmentAction { _ in tab = .activity })
        .environment(\.selectTab, EnvironmentAction { tab = $0 })
    }

    /// The web's line icons. A symbol name would take the tab bar's fill variant, so each is handed over as a finished image.
    private func outline(_ title: String, _ symbol: String) -> some View {
        Label { Text(title) } icon: { Image(uiImage: UIImage(systemName: symbol) ?? UIImage()) }
    }
}
