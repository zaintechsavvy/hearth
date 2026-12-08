import SwiftUI

enum ThemePreference: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

enum SettingsSection: String, CaseIterable, Identifiable, Hashable {
    case connections, rooms, security, bedtime, appearance, wall, alerts, spotify, calendars, cameras, household, account

    var id: String { rawValue }

    var title: String {
        switch self {
        case .connections: "Connections"
        case .rooms: "Rooms"
        case .security: "Doors and alarm"
        case .bedtime: "Good night"
        case .appearance: "Appearance"
        case .wall: "Wall tablet"
        case .alerts: "Alerts"
        case .spotify: "Spotify"
        case .calendars: "Calendars"
        case .cameras: "Cameras"
        case .household: "Household"
        case .account: "Account"
        }
    }

    var symbol: String {
        switch self {
        case .connections: "powerplug"
        case .rooms: "square.grid.2x2"
        case .security: "checkmark.shield"
        case .bedtime: "moon"
        case .appearance: "paintpalette"
        case .wall: "rectangle.inset.filled"
        case .alerts: "bell"
        case .spotify: "music.note"
        case .calendars: "calendar"
        case .cameras: "video"
        case .household: "person.2"
        case .account: "person.crop.circle"
        }
    }

    /// Only the owner adds connections, Spotify, and cameras, as on the web.
    var ownerOnly: Bool { [.connections, .spotify, .cameras].contains(self) }
}

/// Settings as the web groups them: Your home, This screen, Extras, and People, each section with a line on what is set now.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @State private var model: SettingsModel?
    /// `-settings <section>` opens a section on launch, for screenshots and UI tests.
    @State private var selection = SettingsSection(rawValue: UserDefaults.standard.string(forKey: "settings") ?? "")

    private static let groups: [(title: String, description: String, items: [SettingsSection])] = [
        ("Your home", "Your devices, rooms, and safety.", [.connections, .rooms, .security, .bedtime]),
        ("This screen", "How Hearth looks and behaves here.", [.appearance, .wall, .alerts]),
        ("Extras", "Music, calendars, and cameras.", [.spotify, .calendars, .cameras]),
        ("People", "Your household and account.", [.household, .account]),
    ]

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(Self.groups, id: \.title) { group in
                    Section {
                        ForEach(group.items.filter { !$0.ownerOnly || model?.settings?.owner != false }) { item in
                            NavigationLink(value: item) {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                        Text(summary(item)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                } icon: {
                                    Image(systemName: item.symbol)
                                }
                            }
                        }
                    } header: {
                        Text(group.title)
                    } footer: {
                        Text(group.description)
                    }
                }
                if store.isDemo {
                    Section {
                        Button("Ring the doorbell", systemImage: "bell.and.waves.left.and.right") { Task { await DemoCameras.ring(store) } }
                    } header: {
                        Text("Demo")
                    } footer: {
                        Text("Shows what happens when someone rings: the front door camera, full screen.")
                    }
                }
                Section {
                    if !store.isDemo, let url = URL(string: app.server) {
                        Link("Setting up Hearth", destination: url.appending(path: "guide"))
                        Link("How Hearth works", destination: url.appending(path: "how-it-works"))
                    }
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
        } detail: {
            NavigationStack {
                if let model, let selection {
                    detail(selection).environment(model).id(selection)
                } else {
                    ContentUnavailableView("Choose a setting", systemImage: "gearshape")
                }
            }
        }
        .task {
            let model = model ?? SettingsModel(store: store)
            self.model = model
            await model.load()
        }
    }

    @ViewBuilder private func detail(_ section: SettingsSection) -> some View {
        switch section {
        case .connections: ConnectionsSettings()
        case .rooms: RoomsView()
        case .security: SecuritySettings()
        case .bedtime: BedtimeSettings()
        case .appearance: AppearanceSettings()
        case .wall: WallSettingsView()
        case .alerts: AlertsSettings()
        case .spotify: SpotifySettings()
        case .calendars: CalendarsSettings()
        case .cameras: CamerasSettings()
        case .household: HouseholdSettings()
        case .account: AccountSettings()
        }
    }

    private func summary(_ section: SettingsSection) -> String {
        let settings = model?.settings
        let count = { (n: Int, one: String, many: String) in n == 0 ? "None added" : "\(n) \(n == 1 ? one : many)" }
        switch section {
        case .connections: return settings.map { $0.integrations.isEmpty ? "Nothing connected yet" : $0.integrations.map(\.name).joined(separator: ", ") } ?? " "
        case .rooms: return "Names and order"
        case .security: return store.snapshot?.openMethod == "pin" ? "Opened with the household PIN" : "Opened with a hold"
        case .bedtime: return "What one hold does at night"
        case .appearance: return "Theme, background, and tiles"
        case .wall: return wall.settings.enabled ? "On" : "A screen that stays on the wall"
        case .alerts: return "What the home tells you about"
        case .spotify: return settings.map { $0.spotify.linked ? "Signed in\($0.spotify.account.map { " as \($0)" } ?? "")" : "Not connected" } ?? " "
        case .calendars: return settings.map { count($0.calendars.count, "calendar", "calendars") } ?? " "
        case .cameras: return settings.map { count($0.cameras.count, "camera", "cameras") } ?? " "
        case .household:
            guard let settings else { return " " }
            if !settings.owner { return "\(settings.ownerName)'s home" }
            return settings.members.isEmpty ? "Just you" : "You and \(settings.members.count) \(settings.members.count == 1 ? "other" : "others")"
        case .account: return app.account?.email ?? ""
        }
    }
}

/// A row's title over a line on what it does, as the web's settings rows read.
struct SettingRow<Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

extension SettingRow where Trailing == EmptyView {
    init(title: String, detail: String) { self.init(title: title, detail: detail) { EmptyView() } }
}

/// The model's last error, in red, as each web section shows "Could not save".
struct SettingsError: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        if let error = model.error {
            Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.footnote) }
        }
    }
}

/// The web's "More options": settings most people never change, folded away until asked for.
struct MoreOptions<Content: View>: View {
    var label = "More options"
    @ViewBuilder var content: Content
    @State private var open = false

    var body: some View {
        Section {
            DisclosureGroup(label, isExpanded: $open) { content }
        }
    }
}
