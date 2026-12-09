import SwiftUI

enum ThemePreference: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

enum SettingsSection: String, CaseIterable, Identifiable, Hashable {
    case connections, rooms, security, bedtime, appearance, wall, alerts, spotify, calendars, cameras, household, account, extras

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
        case .extras: "Try the extras"
        }
    }

    var symbol: String {
        switch self {
        case .connections: "powerplug.portrait"
        case .rooms: "square.grid.2x2"
        case .security: "checkmark.shield"
        case .bedtime: "moon"
        case .appearance: "paintpalette"
        case .wall: "ipad"
        case .alerts: "bell"
        case .spotify: "music.note"
        case .calendars: "calendar"
        case .cameras: "camera"
        case .household: "person.2"
        case .account: "person"
        case .extras: "sparkles"
        }
    }

    /// Only the owner adds connections, Spotify, and cameras, as on the web.
    var ownerOnly: Bool { [.connections, .spotify, .cameras].contains(self) }
}

/// Settings as the web lays them out: a glass list of described groups (Your home, This screen, Extras, People) over the
/// background, beside the open section on iPad, and on iPhone a list whose sections push in with a way back.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @Environment(\.horizontalSizeClass) private var size
    @Environment(\.colorScheme) private var scheme
    @AppStorage(Accent.key) private var accent = Accent.neutral
    @State private var model: SettingsModel?
    /// `-settings <section>` opens a section on launch, for screenshots and UI tests.
    @State private var selection = SettingsSection(rawValue: UserDefaults.standard.string(forKey: "settings") ?? "")
    @State private var path: [SettingsSection] = SettingsSection(rawValue: UserDefaults.standard.string(forKey: "settings") ?? "").map { [$0] } ?? []

    private static let groups: [(title: String, description: String, items: [SettingsSection])] = [
        ("Your home", "Your devices, rooms, and safety.", [.connections, .rooms, .security, .bedtime]),
        ("This screen", "How Hearth looks and behaves here.", [.appearance, .wall, .alerts]),
        ("Extras", "Music, calendars, and cameras.", [.spotify, .calendars, .cameras]),
        ("People", "Your household and account.", [.household, .account]),
        ("Demo", "Widgets, Live Activities, and notifications.", [.extras]),
    ]

    private var visible: [(title: String, description: String, items: [SettingsSection])] {
        Self.groups.map { ($0.title, $0.description, $0.items.filter(shows)) }.filter { !$0.items.isEmpty }
    }

    private func shows(_ item: SettingsSection) -> Bool {
        if item == .extras {
            #if DEBUG
            return true
            #else
            return store.isDemo
            #endif
        }
        return !item.ownerOnly || model?.settings?.owner != false
    }

    var body: some View {
        Group {
            if size == .regular { wide } else { narrow }
        }
        .task {
            let model = model ?? SettingsModel(store: store)
            self.model = model
            await model.load()
        }
    }

    private var wide: some View {
        let open = selection ?? visible.first?.items.first ?? .rooms
        return HStack(alignment: .top, spacing: 32) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    list(wide: true, open: open)
                    footer
                }
                .padding(.vertical, 24)
            }
            .scrollIndicators(.hidden)
            .frame(width: 248)
            ScrollView {
                section(open)
                    .padding(.vertical, 24)
                    .id(open)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: 1048)
        .frame(maxWidth: .infinity)
        .background { Wallpaper(background: app.background, photo: app.photo) }
    }

    private var narrow: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader(title: "Settings", subtitle: "Your home, this screen, and the people in it")
                    list(wide: false, open: nil)
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .background { Wallpaper(background: app.background, photo: app.photo) }
            .navigationTitle("Settings")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: SettingsSection.self) { item in
                ScrollView {
                    section(item).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
                }
                .background { Wallpaper(background: app.background, photo: app.photo) }
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
            }
        }
    }

    /// The open section, on its own pane of glass when the background is a photo, as the web's `.sections` is.
    @ViewBuilder private func section(_ item: SettingsSection) -> some View {
        if let model {
            let content = detail(item).environment(model).tint(accent.color ?? Color(white: scheme == .dark ? 0.62 : 0.14))
            if app.background.showsPhoto {
                content.padding(size == .regular ? 20 : 16).padding(.horizontal, size == .regular ? 0 : -8).settingsGlass(.surface)
            } else {
                content
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 200)
        }
    }

    private func list(wide: Bool, open: SettingsSection?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(visible.enumerated()), id: \.element.title) { index, group in
                if index > 0 { SettingsInk.hairline.frame(height: 1).padding(.vertical, 8) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.title).font(.caption.weight(.medium))
                    Text(group.description).font(.caption)
                }
                .foregroundStyle(SettingsInk.muted)
                .padding(.horizontal, 8)
                .padding(.top, 2)
                .padding(.bottom, 6)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                ForEach(group.items) { item in
                    if wide {
                        Button {
                            Haptics.tick()
                            selection = item
                        } label: {
                            SidebarItem(item: item, summary: nil, chosen: item == open)
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 2)
                    } else {
                        NavigationLink(value: item) { SidebarItem(item: item, summary: summary(item), chosen: false) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(6)
        .settingsGlass(.pane)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.isDemo {
                Button("Ring the doorbell", systemImage: "bell.and.waves.left.and.right") { Task { await DemoCameras.ring(store) } }
                    .buttonStyle(.settings(small: true))
                    .padding(.bottom, 4)
            }
            if !store.isDemo, let url = URL(string: app.server) {
                Link("Setting up Hearth", destination: url.appending(path: "guide")).underline()
                Link("How Hearth works", destination: url.appending(path: "how-it-works")).underline()
            }
            Text("Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .foregroundStyle(SettingsInk.muted)
                .monospacedDigit()
        }
        .font(.caption)
        .tint(.secondary)
        .padding(.horizontal, 12)
        .onBackground()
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
        case .extras: ExtrasSettings()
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
        case .extras: return "Live Activities, notifications, and widgets"
        }
    }
}

/// A section in the list: its icon in a small tile, its name, and on iPhone a line on what is set now and a chevron.
private struct SidebarItem: View {
    let item: SettingsSection
    let summary: String?
    let chosen: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let roomy = summary != nil
        HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: roomy ? 15 : 14, weight: .regular))
                .foregroundStyle(chosen ? (dark ? Color.black : .white) : .secondary)
                .frame(width: roomy ? 32 : 28, height: roomy ? 32 : 28)
                .background(RoundedRectangle(cornerRadius: roomy ? 9 : 8, style: .continuous).fill(chosen ? Color.primary : Color.primary.opacity(0.08)))
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(roomy ? .callout.weight(.medium) : .subheadline.weight(.medium)).foregroundStyle(.primary)
                if let summary { Text(summary).font(.caption).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if roomy { Image(systemName: "chevron.right").font(.footnote.weight(.medium)).foregroundStyle(SettingsInk.muted) }
        }
        .padding(roomy ? 8 : 4)
        .padding(.horizontal, roomy ? 0 : 4)
        .frame(minHeight: roomy ? 56 : 40)
        .background {
            if chosen {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(dark ? Color.white.opacity(0.13) : .white.opacity(0.95))
                    .shadow(color: Color(hex: "#1c2433").opacity(dark ? 0 : 0.1), radius: 4, y: 2)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityAddTraits(chosen ? .isSelected : [])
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
