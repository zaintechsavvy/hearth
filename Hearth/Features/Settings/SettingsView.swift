import SwiftUI

enum ThemePreference: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

enum SettingsSection: String, CaseIterable, Identifiable, Hashable {
    case account, connections, rooms, cameras, household, automations, security, bedtime, alerts, appearance, wall, spotify, calendars, extras

    var id: String { rawValue }

    /// `-settings <section>` opens a section on launch, for screenshots and UI tests; `-tab automations` and `-automation`
    /// open Automations.
    static var launch: SettingsSection? {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "tab") == "automations" || defaults.string(forKey: "automation") != nil { return .automations }
        return SettingsSection(rawValue: defaults.string(forKey: "settings") ?? "")
    }

    static let groups: [[SettingsSection]] = [
        [.connections, .rooms, .cameras, .household],
        [.automations, .security, .bedtime, .alerts],
        [.appearance, .wall],
        [.spotify, .calendars, .extras],
    ]

    var title: String {
        switch self {
        case .account: "Account"
        case .connections: "Connections"
        case .rooms: "Rooms"
        case .cameras: "Cameras"
        case .household: "Household"
        case .automations: "Automations"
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

    /// An outline symbol, drawn in one quiet ink.
    var symbol: String {
        switch self {
        case .account: "person.crop.circle"
        case .connections: "powerplug"
        case .rooms: "square.split.2x2"
        case .cameras: "video"
        case .household: "person.2"
        case .automations: "point.3.connected.trianglepath.dotted"
        case .security: "lock"
        case .bedtime: "moon"
        case .alerts: "bell"
        case .appearance: "paintpalette"
        case .wall: "ipad.landscape"
        case .spotify: "music.note"
        case .calendars: "calendar"
        case .extras: "sparkles"
        }
    }

    /// Only the owner adds connections, Spotify, and cameras, as on the web.
    var ownerOnly: Bool { [.connections, .spotify, .cameras].contains(self) }
}

/// Settings on the wallpaper like the other tabs, in Appearance's frosted sections: who is signed in, then each group of
/// rows with what each is set to now, every row pushing its page.
struct SettingsView: View {
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app
    @State private var model: SettingsModel?

    var body: some View {
        Group {
            if let model { SettingsStack().environment(model) } else { Wallpaper(background: app.background, photo: app.photo) }
        }
        .task {
            let model = model ?? SettingsModel(store: store)
            self.model = model
            await model.load()
        }
    }
}

private struct SettingsStack: View {
    @State private var path = SettingsSection.launch.map { [$0] } ?? []

    var body: some View {
        NavigationStack(path: $path) {
            SettingsRoot()
                .glassTitle("Settings")
                .navigationDestination(for: SettingsSection.self) { SettingsDetail(section: $0) }
        }
    }
}

private struct SettingsRoot: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(WallController.self) private var wall
    @ScaledMetric(relativeTo: .body) private var avatar = 44.0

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
        let facts = SettingsFacts(settings: model.settings, snapshot: store.snapshot, background: app.background, wallOn: wall.settings.enabled, account: app.account)
        GlassForm {
            if let account = app.account {
                Section {
                    NavigationLink(value: SettingsSection.account) {
                        HStack(spacing: Space.s) {
                            Avatar(name: account.name, id: account.email).frame(width: avatar, height: avatar)
                            TwoLine(title: account.name, detail: store.isDemo ? "Demo home" : account.email)
                        }
                    }
                    .accessibilityIdentifier("accountRow")
                }
            }
            ForEach(groups, id: \.self) { group in
                Section {
                    ForEach(group) { item in
                        NavigationLink(value: item) {
                            LabeledContent {
                                HStack(spacing: Space.xs) {
                                    if item == .connections, let status = store.snapshot?.integrations.first { StatusDot(health: .of(status, in: store)) }
                                    if let value = facts.value(item) { Text(value).contentTransition(.numericText()) }
                                }
                            } label: {
                                Label(item.title, systemImage: item.symbol)
                            }
                        }
                    }
                }
            }
            if !store.isDemo, let url = URL(string: app.server) {
                Section {
                    Link(destination: url.appending(path: "guide")) { Label("Setup Guide", systemImage: "book") }
                    Link(destination: url.appending(path: "how-it-works")) { Label("How Hearth Works", systemImage: "questionmark.circle") }
                }
                .foregroundStyle(.primary)
            }
            Section {} footer: {
                GlassFooter("Hearth \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
            }
        }
        .labelStyle(OutlineLabel())
        .listSectionSpacing(Space.l)
        .calmChange(groups)
    }
}

/// A row's outline symbol in a fixed column, in the secondary ink, so the titles line up and colour stays for values.
struct OutlineLabel: LabelStyle {
    @ScaledMetric(relativeTo: .body) private var column = 28.0

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Space.s) {
            configuration.icon.foregroundStyle(.secondary).frame(width: column)
            configuration.title.alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
    }
}

/// What each section is set to now, worded for the right of its row.
@MainActor
struct SettingsFacts {
    let settings: HomeSettings?
    let snapshot: HomeSnapshot?
    let background: SyncedBackground
    let wallOn: Bool
    let account: Account?

    var people: [String] {
        guard let settings else { return account.map { [$0.firstName] } ?? [] }
        return [settings.ownerName] + settings.members.map(\.name).filter { $0 != settings.ownerName }
    }

    private var alertsOn: Int {
        guard let alerts = settings?.alerts else { return 0 }
        return [alerts.doorbell, alerts.safety, alerts.locks, alerts.timers, alerts.medications].filter { $0 }.count
    }

    func value(_ section: SettingsSection) -> String? {
        let count = { (n: Int) in n == 0 ? "None" : "\(n)" }
        switch section {
        case .connections: return settings.map { $0.integrations.count == 1 ? $0.integrations[0].name : count($0.integrations.count) }
        case .rooms: return snapshot.map { count($0.rooms.count) }
        case .cameras:
            let own = (snapshot?.cameras.count ?? settings?.cameras.count ?? 0) + (snapshot?.devices.filter { $0.kind == "camera" }.count ?? 0)
            let apple = HomeKitCameras.shared.enabled ? HomeKitCameras.shared.cameras.count : 0
            return own == 0 && apple > 0 ? "Apple Home" : count(own + apple)
        case .household: return settings.map { $0.owner ? (people.count > 1 ? "\(people.count) People" : "Just You") : $0.ownerName }
        case .security: return (settings?.security.method ?? snapshot?.openMethod) == "pin" ? "PIN" : "Hold"
        case .bedtime: return snapshot?.bedtime?.chosen == true ? "On" : "Off"
        case .alerts: return settings.map { _ in alertsOn == 5 ? "All On" : alertsOn == 0 ? "Off" : "\(alertsOn) of 5" }
        case .appearance: return BackgroundPage.name(background)
        case .wall: return wallOn ? "On" : "Off"
        case .spotify: return settings.map { $0.spotify.linked ? $0.spotify.account ?? "On" : "Off" }
        case .calendars: return settings.map { count($0.calendars.count) }
        case .account, .automations, .extras: return nil
        }
    }
}

/// A section's page, titled in the navigation bar.
struct SettingsDetail: View {
    let section: SettingsSection

    var body: some View {
        content
            .labelStyle(OutlineLabel())
            .glassTitle(section.title)
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .account: AccountSettings()
        case .connections: ConnectionsSettings()
        case .rooms: RoomsView()
        case .cameras: CamerasSettings()
        case .household: HouseholdSettings()
        case .automations: AutomationsView()
        case .security: SecuritySettings()
        case .bedtime: BedtimeSettings()
        case .alerts: AlertsSettings()
        case .appearance: AppearanceSettings()
        case .wall: ScrollView { WallSettingsView().padding(.vertical, Space.m) }.glassBackdrop()
        case .spotify: SpotifySettings()
        case .calendars: CalendarsSettings()
        case .extras: ExtrasSettings()
        }
    }
}
