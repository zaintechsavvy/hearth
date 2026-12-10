import SwiftUI

/// The Settings directions under review, picked with `-settingsStyle 1|2|3` in debug builds. Without it Settings is unchanged.
enum SettingsStyle: Int {
    case glass = 1, tiles, editorial

    static var launch: SettingsStyle? {
        #if DEBUG
        SettingsStyle(rawValue: UserDefaults.standard.integer(forKey: "settingsStyle"))
        #else
        nil
        #endif
    }
}

@MainActor
struct SettingsGroup: Identifiable, Hashable {
    let title: String
    let items: [SettingsSection]
    var id: String { title }

    static var all: [SettingsGroup] {
        [
            SettingsGroup(title: "Home", items: [.connections, .rooms, .cameras, .household]),
            SettingsGroup(title: "Safety", items: [.security, .bedtime]),
            SettingsGroup(title: UIDevice.current.userInterfaceIdiom == .pad ? "This iPad" : "This iPhone", items: [.appearance, .wall, .alerts]),
            SettingsGroup(title: "Extras", items: [.spotify, .calendars, .extras]),
        ]
    }
}

extension SettingsSection {
    /// The outline symbol the prototypes draw in a single ink.
    var line: String {
        switch self {
        case .account: "person.crop.circle"
        case .connections: "powerplug"
        case .rooms: "square.split.2x2"
        case .cameras: "video"
        case .household: "person.2"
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
}

/// What each section is set to now, worded for the right of a row or the foot of a tile.
@MainActor
struct SettingsFacts {
    let settings: HomeSettings?
    let snapshot: HomeSnapshot?
    let background: SyncedBackground
    let wallOn: Bool
    let demo: Bool
    let account: Account?

    var people: [String] {
        guard let settings else { return account.map { [$0.firstName] } ?? [] }
        return [settings.ownerName] + settings.members.map(\.name).filter { $0 != settings.ownerName }
    }

    var home: String {
        guard let owner = settings?.ownerName ?? account?.firstName else { return "Home" }
        return "\(owner)'s Home"
    }

    var devices: Int { snapshot?.devices.count ?? 0 }

    var summary: String {
        let who = ListFormatter.localizedString(byJoining: people)
        return [who, devices > 0 ? "\(devices) devices" : nil, demo ? "Demo" : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The first connection's name and whether it is reachable.
    var connection: (name: String, ok: Bool)? {
        guard let first = snapshot?.integrations.first ?? settings?.integrations.first.map({ IntegrationStatus(id: $0.id, name: $0.name, ok: true) }) else { return nil }
        return (first.name, first.ok)
    }

    var alertsOn: Int {
        guard let alerts = settings?.alerts else { return 0 }
        return [alerts.doorbell, alerts.safety, alerts.locks, alerts.timers, alerts.medications].filter { $0 }.count
    }

    func value(_ section: SettingsSection) -> String? {
        switch section {
        case .connections: settings.map { $0.integrations.count == 1 ? $0.integrations[0].name : "\($0.integrations.count) connected" }
        case .rooms: snapshot.map { "\($0.rooms.count)" }
        case .cameras: settings.map { $0.cameras.isEmpty ? "None" : "\($0.cameras.count)" }
        case .household: people.count > 1 ? "\(people.count) people" : "Just you"
        case .security: (settings?.security.method ?? snapshot?.openMethod) == "pin" ? "PIN" : "Hold to open"
        case .bedtime: snapshot?.bedtime?.chosen == true ? "On" : "Off"
        case .alerts: settings.map { _ in alertsOn == 5 ? "All on" : alertsOn == 0 ? "Off" : "\(alertsOn) of 5" }
        case .appearance: BackgroundPage.name(background)
        case .wall: wallOn ? "On" : "Off"
        case .spotify: settings.map { $0.spotify.linked ? $0.spotify.account ?? "Linked" : "Not linked" }
        case .calendars: settings.map { $0.calendars.isEmpty ? "None" : "\($0.calendars.count)" }
        case .account, .extras: nil
        }
    }
}

/// Settings in one of the review directions: a single stack that pushes each section, with no split view.
struct SettingsPrototype: View {
    let style: SettingsStyle
    let shows: (SettingsSection) -> Bool
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(WallController.self) private var wall
    @State private var path = SettingsSection.launch.map { [$0] } ?? []

    var body: some View {
        let facts = SettingsFacts(settings: model.settings, snapshot: store.snapshot, background: app.background, wallOn: wall.settings.enabled, demo: store.isDemo, account: app.account)
        let groups = SettingsGroup.all.map { SettingsGroup(title: $0.title, items: $0.items.filter(shows)) }.filter { !$0.items.isEmpty }
        NavigationStack(path: $path) {
            root(groups, facts)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: SettingsSection.self) { page($0) }
        }
    }

    @ViewBuilder private func root(_ groups: [SettingsGroup], _ facts: SettingsFacts) -> some View {
        switch style {
        case .glass: GlassSettings(groups: groups, facts: facts)
        case .tiles: TileSettings(groups: groups, facts: facts)
        case .editorial: EditorialSettings(groups: groups, facts: facts)
        }
    }

    @ViewBuilder private func page(_ section: SettingsSection) -> some View {
        switch (section, style) {
        case (.appearance, .glass): GlassAppearance()
        case (.appearance, .tiles): TileAppearance()
        case (.appearance, .editorial): EditorialAppearance()
        case (_, .editorial): SettingsDetail(section: section).scrollContentBackground(.hidden).background { EditorialPaper() }
        default: SettingsDetail(section: section).scrollContentBackground(.hidden).background { Wallpaper(background: app.background, photo: app.photo) }
        }
    }
}

/// A person as an initial on a warm disc, its colour fixed by their name.
struct Avatar: View {
    let name: String
    private static let palette = ["#e8875b", "#4fa39b", "#8f7ad8", "#de6a86", "#6890d6", "#d7a03c"]

    var body: some View {
        let tint = Color(hex: Self.palette[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Self.palette.count])
        GeometryReader { proxy in
            Circle()
                .fill(LinearGradient(colors: [tint.mix(with: .white, by: 0.22), tint], startPoint: .top, endPoint: .bottom))
                .overlay {
                    Text(name.prefix(1).uppercased())
                        .font(.system(size: proxy.size.width * 0.44, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
        }
        .accessibilityHidden(true)
    }
}

/// Up to four people, overlapping, each ringed so they separate.
struct AvatarStack: View {
    let names: [String]
    var size: CGFloat = 36
    var ring: Color = .white

    var body: some View {
        HStack(spacing: -size * 0.3) {
            ForEach(Array(names.prefix(4).enumerated()), id: \.offset) { _, name in
                Avatar(name: name).frame(width: size, height: size).padding(2).background(ring, in: .circle)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(ListFormatter.localizedString(byJoining: names))
    }
}

/// A background someone can pick on the Appearance page, with the gradient body the server saves for a gradient.
@MainActor
struct BackgroundOption: Identifiable {
    let id: String
    let name: String
    let background: SyncedBackground
    var gradient: JSONValue?

    static func choices(dark: Bool) -> [BackgroundOption] {
        let stills = [("lake", "Lake"), ("studio", "Studio"), ("linen", "Linen"), ("slate", "Slate")]
        let meshes = dark ? [("nightfall", "Nightfall"), ("orchid", "Orchid"), ("blush", "Blush"), ("graphite", "Graphite")] : []
        let presets = (stills + meshes).map { BackgroundOption(id: $0.0, name: $0.1, background: SyncedBackground(wallpaper: $0.0, gradient: nil, photo: nil)) }
        let samples = [("Ocean", ["#0f2a5c", "#7fb2f0"]), ("Forest", ["#1d3b2a", "#a9c5a0"]), ("Sunset", ["#9a3412", "#fdba74"])].map { name, colors in
            let made = BackgroundPage.gradient(id: name.lowercased(), name: name, colors: colors)
            return BackgroundOption(id: name.lowercased(), name: name, background: made.background, gradient: made.json)
        }
        return presets + samples
    }

    func matches(_ current: SyncedBackground) -> Bool {
        background.wallpaper == current.wallpaper && (current.wallpaper != "gradient" || background.gradient?.colors == current.gradient?.colors)
    }
}

/// A background drawn small: the Lake photo unblurred, anything else as the wallpaper draws it, with a faint dashboard on it
/// so even the plainest still reads as a screen.
struct BackgroundPreview: View {
    let background: SyncedBackground
    var dashboard = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Color.clear
            .overlay {
                if background.wallpaper == "lake" { Image("Lake").resizable().scaledToFill() } else { Wallpaper(background: background, photo: nil) }
            }
            .overlay { if dashboard { silhouette } }
            .clipped()
    }

    private var silhouette: some View {
        let ink = Wallpaper.isDark(background, scheme: scheme) ? Color.white.opacity(0.26) : Color.black.opacity(0.07)
        return GeometryReader { proxy in
            let unit = proxy.size.width
            VStack(alignment: .leading, spacing: unit * 0.06) {
                Capsule().fill(ink).frame(width: unit * 0.42, height: unit * 0.07)
                Grid(horizontalSpacing: unit * 0.06, verticalSpacing: unit * 0.06) {
                    ForEach(0..<3, id: \.self) { _ in
                        GridRow {
                            ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: unit * 0.07, style: .continuous).fill(ink).aspectRatio(1, contentMode: .fit) }
                        }
                    }
                }
            }
            .padding(unit * 0.12)
            .padding(.top, unit * 0.06)
        }
        .accessibilityHidden(true)
    }
}

extension AppModel {
    func pick(_ option: BackgroundOption) {
        Haptics.tick()
        Task {
            do { try await choose(option.background, gradient: option.gradient) } catch { Haptics.error() }
        }
    }
}
