import SwiftUI

enum ThemePreference: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

enum SettingsSection: String, CaseIterable, Identifiable, Hashable {
    case account, connections, rooms, cameras, household, security, bedtime, alerts, appearance, wall, spotify, calendars, extras

    var id: String { rawValue }

    /// `-settings <section>` opens a section on launch, for screenshots and UI tests.
    static var launch: SettingsSection? { SettingsSection(rawValue: UserDefaults.standard.string(forKey: "settings") ?? "") }

    static let groups: [[SettingsSection]] = [[.connections, .rooms, .cameras, .household], [.security, .bedtime, .alerts], [.appearance, .wall], [.spotify, .calendars], [.extras]]

    var title: String {
        switch self {
        case .account: "Account"
        case .connections: "Connections"
        case .rooms: "Rooms"
        case .cameras: "Cameras"
        case .household: "Household"
        case .security: "Doors & Alarm"
        case .bedtime: "Good Night"
        case .alerts: "Notifications"
        case .appearance: "Appearance"
        case .wall: "Wall Tablet"
        case .spotify: "Spotify"
        case .calendars: "Calendars"
        case .extras: "Try the Extras"
        }
    }

    var symbol: String {
        switch self {
        case .account: "person.crop.circle.fill"
        case .connections: "powerplug.portrait.fill"
        case .rooms: "square.split.2x2.fill"
        case .cameras: "video.fill"
        case .household: "person.2.fill"
        case .security: "lock.fill"
        case .bedtime: "moon.fill"
        case .alerts: "bell.badge.fill"
        case .appearance: "paintbrush.fill"
        case .wall: "ipad.landscape"
        case .spotify: "music.note"
        case .calendars: "calendar"
        case .extras: "sparkles"
        }
    }

    var color: Color {
        switch self {
        case .account: .gray
        case .connections: .blue
        case .rooms: .orange
        case .cameras: .gray
        case .household: .teal
        case .security: .green
        case .bedtime: .indigo
        case .alerts: .red
        case .appearance: .cyan
        case .wall: .purple
        case .spotify: .green
        case .calendars: .red
        case .extras: .pink
        }
    }

    /// Only the owner adds connections, Spotify, and cameras, as on the web.
    var ownerOnly: Bool { [.connections, .spotify, .cameras].contains(self) }
}

/// Settings as Apple's apps lay them out: an inset grouped list of sections, each opening its own page, beside the open
/// page in a split view on iPad and pushed onto a stack on iPhone.
struct SettingsView: View {
    @Environment(HomeStore.self) private var store
    @State private var model: SettingsModel?

    var body: some View {
        Group {
            if let model { SettingsContainer().environment(model) } else { Color(.systemGroupedBackground).ignoresSafeArea() }
        }
        .task {
            let model = model ?? SettingsModel(store: store)
            self.model = model
            await model.load()
        }
    }
}

private struct SettingsContainer: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var size
    @AppStorage(Accent.key) private var accent = Accent.neutral
    @State private var selection = SettingsSection.launch
    @State private var path = SettingsSection.launch.map { [$0] } ?? []

    private var groups: [[SettingsSection]] {
        SettingsSection.groups.map { $0.filter(shows) }.filter { !$0.isEmpty }
    }

    private func shows(_ item: SettingsSection) -> Bool {
        if item == .extras {
            #if DEBUG
            return true
            #else
            return store.isDemo
            #endif
        }
        return !item.ownerOnly || model.settings?.owner != false
    }

    var body: some View {
        Group {
            if let style = SettingsStyle.launch {
                SettingsPrototype(style: style, shows: shows)
            } else if size == .regular {
                NavigationSplitView {
                    SettingsList(groups: groups, selection: $selection)
                } detail: {
                    NavigationStack {
                        ZStack {
                            if let selection { SettingsDetail(section: selection).id(selection).transition(.opacity) }
                        }
                        .calmChange(selection)
                    }
                }
                .navigationSplitViewStyle(.balanced)
                .onAppear { if selection == nil { selection = groups.first?.first } }
            } else {
                NavigationStack(path: $path) {
                    SettingsList(groups: groups, selection: nil)
                        .navigationDestination(for: SettingsSection.self) { SettingsDetail(section: $0) }
                }
            }
        }
        .toggleStyle(SettingsSwitch(tint: accent.color))
    }
}

/// The root list: who is signed in, then each group of sections with what it is set to now.
private struct SettingsList: View {
    let groups: [[SettingsSection]]
    let selection: Binding<SettingsSection?>?
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(WallController.self) private var wall
    @AppStorage("theme") private var theme = ThemePreference.system

    var body: some View {
        Group {
            if let selection { List(selection: selection) { rows } } else { List { rows } }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Settings")
        .calmChange(groups)
    }

    @ViewBuilder private var rows: some View {
        if let account = app.account {
            Section {
                NavigationLink(value: SettingsSection.account) { AccountHeader(name: account.name, home: home) }
            }
        }
        ForEach(groups, id: \.self) { group in
            Section {
                ForEach(group) { item in
                    NavigationLink(value: item) { SettingsLabel(title: item.title, symbol: item.symbol, color: item.color, value: value(item), selected: selection?.wrappedValue == item) }
                }
            } footer: {
                if group == groups.last, store.isDemo { version }
            }
        }
        if !store.isDemo, let url = URL(string: app.server) {
            Section {
                Link(destination: url.appending(path: "guide")) { SettingsLabel(title: "Setup Guide", symbol: "book.fill", color: .gray) }
                Link(destination: url.appending(path: "how-it-works")) { SettingsLabel(title: "How Hearth Works", symbol: "questionmark", color: .gray) }
            } footer: {
                version
            }
            .foregroundStyle(.primary)
        }
    }

    private var version: some View {
        Text("Hearth \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").monospacedDigit()
    }

    private var home: String {
        guard !store.isDemo else { return "Demo Home" }
        guard let settings = model.settings else { return app.account?.email ?? "" }
        if settings.owner { return settings.members.isEmpty ? "Your Home" : "Home with \(settings.members.count + 1) people" }
        return "\(settings.ownerName)'s Home"
    }

    private func value(_ item: SettingsSection) -> String? {
        let settings = model.settings
        let count = { (n: Int) in n == 0 ? "None" : "\(n)" }
        switch item {
        case .connections: return settings.map { $0.integrations.count == 1 ? $0.integrations[0].name : count($0.integrations.count) }
        case .rooms: return store.snapshot.map { count($0.rooms.count) }
        case .cameras: return settings.map { count($0.cameras.count) }
        case .household: return settings.map { $0.owner ? ($0.members.isEmpty ? "Just You" : "\($0.members.count + 1) People") : $0.ownerName }
        case .security: return (settings?.security.method ?? store.snapshot?.openMethod) == "pin" ? "PIN" : "Hold"
        case .bedtime: return store.snapshot?.bedtime?.chosen == true ? "On" : "Off"
        case .appearance: return theme.title
        case .wall: return wall.settings.enabled ? "On" : "Off"
        case .spotify: return settings.map { $0.spotify.linked ? "On" : "Off" }
        case .calendars: return settings.map { count($0.calendars.count) }
        case .account, .alerts, .extras: return nil
        }
    }
}

/// The account at the top of the list: a monogram, the name, and whose home this is.
private struct AccountHeader: View {
    let name: String
    let home: String
    @ScaledMetric(relativeTo: .title3) private var side = 60.0

    var body: some View {
        HStack(spacing: 14) {
            Monogram(name: name).frame(width: side, height: side)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.title3.weight(.semibold))
                Text(home).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your account")
    }
}

/// Initials on a soft grey disc, as Contacts draws someone without a photo.
struct Monogram: View {
    let name: String

    var body: some View {
        let initials = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        GeometryReader { proxy in
            Circle()
                .fill(LinearGradient(colors: [Color(hex: "#a5abb8"), Color(hex: "#858994")], startPoint: .top, endPoint: .bottom))
                .overlay { Text(initials.uppercased()).font(.system(size: proxy.size.width * 0.4, weight: .medium, design: .rounded)).foregroundStyle(.white) }
        }
        .accessibilityHidden(true)
    }
}

/// A section's page, titled in the navigation bar.
struct SettingsDetail: View {
    let section: SettingsSection

    var body: some View {
        content
            .navigationTitle(section.title)
            .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .account: AccountSettings()
        case .connections: ConnectionsSettings()
        case .rooms: RoomsView()
        case .cameras: CamerasSettings()
        case .household: HouseholdSettings()
        case .security: SecuritySettings()
        case .bedtime: BedtimeSettings()
        case .alerts: AlertsSettings()
        case .appearance: AppearanceSettings()
        case .wall: ScrollView { WallSettingsView().padding(.horizontal, Space.m).padding(.vertical, Space.l) }.background(Color(.systemGroupedBackground))
        case .spotify: SpotifySettings()
        case .calendars: CalendarsSettings()
        case .extras: ExtrasSettings()
        }
    }
}
