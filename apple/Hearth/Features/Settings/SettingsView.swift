import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable, Hashable {
    case account, connections, appleHome, pages, rooms, cameras, calendars, household, automations, security, bedtime, alerts, appearance, headerLights, wall, backup, spotify

    var id: String { rawValue }

    /// `-settings <section>` opens a section on launch, for screenshots and UI tests; `-tab automations` and `-automation`
    /// open Automations.
    static var launch: SettingsSection? {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "tab") == "automations" || defaults.string(forKey: "automation") != nil { return .automations }
        return SettingsSection(rawValue: defaults.string(forKey: "settings") ?? "")
    }

    static var launchPath: [SettingsSection] { launch.map { [$0.parent, $0].compactMap(\.self) } ?? [] }

    static let groups: [SettingsGroup] = [
        SettingsGroup(title: "Home", items: [.connections, .appleHome, .pages, .rooms, .cameras, .calendars, .household]),
        SettingsGroup(title: nil, items: [.automations]),
        SettingsGroup(title: "Security", items: [.security, .bedtime]),
        SettingsGroup(title: nil, items: [.alerts]),
        SettingsGroup(title: "Display", items: [.appearance, .headerLights, .wall]),
        SettingsGroup(title: "General", items: [.backup]),
    ]

    /// The page a section is reached through, when it is not a row of its own.
    var parent: SettingsSection? { self == .spotify ? .connections : nil }

    var title: String {
        switch self {
        case .account: "Account"
        case .connections: "Connections"
        case .appleHome: "Apple Home"
        case .pages: "Pages"
        case .rooms: "Rooms"
        case .cameras: "Cameras"
        case .household: "Household"
        case .automations: "Automations & Scenes"
        case .security: "Doors & Alarm"
        case .bedtime: "Good Night"
        case .alerts: "Notifications"
        case .appearance: "Appearance"
        case .headerLights: "Header Light Count"
        case .wall: "Wall Tablet"
        case .backup: "Back Up & Restore"
        case .spotify: "Spotify"
        case .calendars: "Calendars"
        }
    }

    /// An outline symbol, drawn in one quiet ink.
    var symbol: String {
        switch self {
        case .account: "person.crop.circle"
        case .connections: "powerplug"
        case .appleHome: "homekit"
        case .pages: "square.grid.2x2"
        case .rooms: "square.split.2x2"
        case .cameras: "video"
        case .household: "person.2"
        case .automations: "point.3.connected.trianglepath.dotted"
        case .security: "lock"
        case .bedtime: "moon"
        case .alerts: "bell"
        case .appearance: "paintpalette"
        case .headerLights: "lightbulb"
        case .wall: "ipad.landscape"
        case .backup: "externaldrive"
        case .spotify: "music.note"
        case .calendars: "calendar"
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
            if let settings = model.settings { app.offer(away: settings.awayAddress) }
        }
    }
}

private struct SettingsStack: View {
    @State private var path = SettingsSection.launchPath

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

    private var groups: [SettingsGroup] {
        SettingsSection.groups.map { SettingsGroup(title: $0.title, items: $0.items.filter(shows)) }.filter { !$0.items.isEmpty }
    }

    private func shows(_ item: SettingsSection) -> Bool {
        (!item.ownerOnly || model.settings?.owner != false) && !(item == .backup && store.isDemo)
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
            ForEach(groups, id: \.items) { group in
                Section {
                    ForEach(group.items) { item in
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
                        .accessibilityIdentifier(item == .headerLights ? "headerLightsRow" : item.rawValue)
                    }
                    if group.title == "General", !store.isDemo, let url = URL(string: app.server) {
                        Link(destination: url.appending(path: "guide")) { Label("Setup Guide", systemImage: "book") }.foregroundStyle(.primary)
                        Link(destination: url.appending(path: "how-it-works")) { Label("How Hearth Works", systemImage: "questionmark.circle") }.foregroundStyle(.primary)
                    }
                } header: {
                    if let title = group.title { GlassHeader(title) }
                }
            }
            Section {
                Link(destination: HearthResources.support) {
                    Label("Hearth Support", systemImage: "questionmark.circle")
                }
                .accessibilityIdentifier("hearthSupport")
                Link(destination: HearthResources.privacy) {
                    Label("Privacy Policy", systemImage: "hand.raised")
                }
                .accessibilityIdentifier("hearthPrivacy")
            } footer: {
                GlassFooter("Hearth \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
            }
        }
        .labelStyle(OutlineLabel())
        .listSectionSpacing(Space.l)
        .contentMargins(.top, Space.xxs, for: .scrollContent)
        .calmChange(groups)
    }
}

/// Rows that belong together on the Settings root, under a heading when there is more than one.
struct SettingsGroup: Hashable {
    let title: String?
    let items: [SettingsSection]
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
        case .pages: return snapshot.map { count($0.pages.count) }
        case .rooms: return snapshot.map { count($0.rooms.count + Place.unlisted($0.devices.compactMap(\.room), $0).count) }
        case .appleHome:
            let cameras = HomeKitCameras.shared, devices = HomeKitDevices.shared
            guard cameras.enabled || devices.enabled else { return "Off" }
            let found = (cameras.enabled ? cameras.cameras.count : 0) + (devices.enabled ? devices.devices.count : 0)
            return found == 0 ? "On" : "\(found)"
        case .cameras: return count((snapshot?.cameras.count ?? settings?.cameras.count ?? 0) + (snapshot?.devices.filter { $0.kind == "camera" }.count ?? 0))
        case .headerLights:
            guard let lights = snapshot?.devices.filter({ $0.kind == "light" }) else { return nil }
            let counted = lights.filter(HeaderLights.shared.counts).count
            return counted == lights.count ? "All" : "\(counted) of \(lights.count)"
        case .household: return settings.map { $0.owner ? (people.count > 1 ? "\(people.count) People" : "Just You") : $0.ownerName }
        case .security: return (settings?.security.method ?? snapshot?.openMethod) == "pin" ? "PIN" : "Hold"
        case .bedtime: return snapshot?.bedtime?.chosen == true ? "On" : "Off"
        case .alerts: return settings.map { _ in alertsOn == 5 ? "All On" : alertsOn == 0 ? "Off" : "\(alertsOn) of 5" }
        case .appearance: return BackgroundPage.name(background)
        case .wall: return wallOn ? "On" : "Off"
        case .calendars: return settings.map { count($0.calendars.count) }
        case .account, .automations, .backup, .spotify: return nil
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
        case .appleHome: HomeKitSettings()
        case .pages: PagesView()
        case .rooms: RoomsView()
        case .cameras: CamerasSettings()
        case .household: HouseholdSettings()
        case .automations: AutomationsView()
        case .security: SecuritySettings()
        case .bedtime: BedtimeSettings()
        case .alerts: AlertsSettings()
        case .appearance: AppearanceSettings()
        case .headerLights: HeaderLightsSettings()
        case .backup: BackupSettings()
        case .wall: ScrollView { WallSettingsView().padding(.vertical, Space.m) }.glassBackdrop()
        case .spotify: SpotifySettings()
        case .calendars: CalendarsSettings()
        }
    }
}
