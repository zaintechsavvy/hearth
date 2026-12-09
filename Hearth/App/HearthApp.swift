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

    /// The `-tab` launch argument, so a screenshot run or a UI test can start on any tab. `-search` and `-ask` start on Search.
    init(launch defaults: UserDefaults) {
        switch defaults.string(forKey: "tab") {
        case "activity": self = .activity
        case "automations": self = .automations
        case "settings": self = .settings
        case "search": self = .search
        default: self = defaults.string(forKey: "search") != nil || defaults.bool(forKey: "ask") ? .search : .home
        }
    }
}

/// The web's four places plus Search: a bar at the bottom on iPhone, and on iPad a bar at the top that opens into a sidebar.
/// Rooms stay on Home as its room filter, and Ask Hearth lives in Search, so neither needs an entry of its own.
struct MainTabs: View {
    @Environment(HomeStore.self) private var store
    @State private var tab = AppTab(launch: .standard)
    @State private var room: String?

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: AppTab.home) { HomeView() } label: { Self.label("Home", "house") }
            Tab(value: AppTab.activity) { ActivityView() } label: { Self.label("Activity", "waveform.path.ecg") }
            Tab(value: AppTab.automations) { AutomationsView() } label: { Self.label("Automations", "point.3.connected.trianglepath.dotted") }
            Tab(value: AppTab.settings) { SettingsView() } label: { Self.label("Settings", "gearshape") }
            Tab(value: AppTab.search, role: .search) { SearchView() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .music(store)
        .environment(\.showActivity, EnvironmentAction { _ in tab = .activity })
        .environment(\.selectTab, EnvironmentAction { tab = $0 })
        .environment(\.homeRoom, $room)
    }

    /// Outlined like the web's icons. The tab bar swaps any symbol for its filled variant, so it gets the outline drawn as a plain image.
    private static func label(_ title: String, _ symbol: String) -> some View {
        Label { Text(title) } icon: { Image(uiImage: outline(symbol)) }
    }

    private static func outline(_ name: String) -> UIImage {
        guard let symbol = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .regular)) else { return UIImage() }
        return UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }.withRenderingMode(.alwaysTemplate)
    }
}
