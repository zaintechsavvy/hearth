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
    case home, activity, automations, settings, search

    /// The `-tab` launch argument, so a screenshot run or a UI test can start on any tab. `-search` and `-ask` start on Search, `-automation` on Automations.
    init(launch defaults: UserDefaults) {
        switch defaults.string(forKey: "tab") {
        case "activity": self = .activity
        case "automations": self = .automations
        case "settings": self = .settings
        case "search": self = .search
        default:
            if defaults.string(forKey: "automation") != nil { self = .automations } else { self = defaults.string(forKey: "search") != nil || defaults.bool(forKey: "ask") ? .search : .home }
        }
    }
}

/// The web's four places plus Search: a bar at the bottom on iPhone, and on iPad a bar at the top that opens into a sidebar.
/// Rooms stay on Home as its room filter, and Ask Hearth lives in Search, so neither needs an entry of its own.
struct MainTabs: View {
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @State private var tab = AppTab.home
    @State private var launched = false
    @State private var room: String?
    @State private var welcoming = false
    @State private var editing = false
    @State private var safeTop: CGFloat = 0

    private var bar: Visibility { wall.settings.enabled ? .hidden : .automatic }

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: AppTab.home) { HomeView().toolbarVisibility(editing || welcoming ? .hidden : bar, for: .tabBar) } label: { Self.label("Home", "house") }
            Tab(value: AppTab.activity) { place(ActivityView()) } label: { Self.label("Activity", "waveform.path.ecg") }
            Tab(value: AppTab.automations) { place(AutomationsView()) } label: { Self.label("Automations", "point.3.connected.trianglepath.dotted") }
            Tab(value: AppTab.settings) { place(SettingsView()) } label: { Self.label("Settings", "gearshape") }
            Tab(value: AppTab.search, role: .search) { place(SearchView()) }
        }
        .tabViewStyle(.tabBarOnly)
        .tabBarMinimizeBehavior(.onScrollDown)
        .music(store, shown: tab == .home && !welcoming && !editing && !wall.settings.enabled)
        .overlay(alignment: .topTrailing) {
            if wall.settings.enabled { WallCorner(tab: $tab, room: $room, safeTop: safeTop) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeTop = $0 }
        .environment(\.showActivity, EnvironmentAction { _ in tab = .activity })
        .environment(\.selectTab, EnvironmentAction { tab = $0 })
        .environment(\.homeRoom, $room)
        .environment(\.homeWelcoming, $welcoming)
        .environment(\.homeEditing, $editing)
        .task(id: store.loaded) {
            guard store.loaded, !launched else { return }
            launched = true
            try? await Task.sleep(for: .milliseconds(300))
            tab = AppTab(launch: .standard)
        }
    }

    /// On a wall tablet the other places start below the corner menu; Home lays its greeting out beside it instead.
    private func place(_ content: some View) -> some View {
        content
            .toolbarVisibility(bar, for: .tabBar)
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: wall.settings.enabled ? WallCorner.size + WallCorner.gap : 0) }
    }

    /// Each drawn once: a new image on every redraw would make the tab bar rebuild its items and move focus each time.
    private static var outlines: [String: UIImage] = [:]

    /// Outlined like the web's icons. The tab bar swaps any symbol for its filled variant, so it gets the outline drawn as a plain image.
    private static func label(_ title: String, _ symbol: String) -> some View {
        Label { Text(title) } icon: { Image(uiImage: outline(symbol)) }
    }

    private static func outline(_ name: String) -> UIImage {
        if let image = outlines[name] { return image }
        guard let symbol = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .regular)) else { return UIImage() }
        let image = UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }.withRenderingMode(.alwaysTemplate)
        outlines[name] = image
        return image
    }
}
