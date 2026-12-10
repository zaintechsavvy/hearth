import SwiftUI

/// Direction 2: Settings as a grid of glass tiles like the dashboard's, each showing what a section holds rather than saying it.
struct TileSettings: View {
    let groups: [SettingsGroup]
    let facts: SettingsFacts
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var size

    private var wide: Bool { size == .regular }

    var body: some View {
        let sections = groups.flatMap(\.items).filter { $0 != .appearance && $0 != .extras }
        let columns = wide ? 3 : 2
        let lead = wide ? Array(sections.prefix(1)) : []
        let rest = Array(sections.dropFirst(lead.count))
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                header
                Grid(horizontalSpacing: Space.s, verticalSpacing: Space.s) {
                    GridRow {
                        tile(.appearance).gridCellColumns(2)
                        ForEach(lead) { tile($0) }
                    }
                    ForEach(Array(stride(from: 0, to: rest.count, by: columns)), id: \.self) { start in
                        GridRow {
                            ForEach(rest[start..<min(start + columns, rest.count)]) { tile($0) }
                        }
                    }
                }
                if groups.contains(where: { $0.items.contains(.extras) }) {
                    NavigationLink(value: SettingsSection.extras) {
                        Label("Try the Extras", systemImage: "sparkles").font(.subheadline.weight(.medium)).padding(.horizontal, Space.m).padding(.vertical, Space.s)
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .frame(maxWidth: .infinity)
                    .onBackground()
                }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 980)
            .padding(.horizontal, wide ? Space.l : Space.m)
            .padding(.bottom, Space.xl)
            .frame(maxWidth: .infinity)
        }
        .background { Wallpaper(background: app.background, photo: app.photo) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Space.m) {
            PageHeader(title: "Settings", subtitle: facts.summary)
            if let account = app.account {
                NavigationLink(value: SettingsSection.account) {
                    Avatar(name: account.name).frame(width: 44, height: 44).padding(3).glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel("Account")
            }
        }
    }

    private func tile(_ section: SettingsSection) -> some View {
        NavigationLink(value: section) {
            SettingsTile(section: section, facts: facts, height: section == .appearance && !wide ? 184 : (wide ? 196 : 156))
        }
    }
}

private struct SettingsTile: View {
    let section: SettingsSection
    let facts: SettingsFacts
    let height: CGFloat
    @Environment(AppModel.self) private var app
    @Environment(MusicStore.self) private var music: MusicStore?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if section == .appearance { appearance } else { standard }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityElement(children: .combine)
    }

    private var standard: some View {
        VStack(alignment: .leading, spacing: 0) {
            visual.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 1) {
                Text(section.title).font(.subheadline.weight(.semibold))
                if let caption { Text(caption).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(.top, Space.xs)
        }
        .padding(Space.m)
        .tileSurface(.rest)
    }

    /// The current background with a tiny dashboard floating on it, so the tile is a glance at the app itself.
    private var appearance: some View {
        ZStack(alignment: .bottomLeading) {
            BackgroundPreview(background: app.background, dashboard: false)
            MiniDashboard().padding(Space.m).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                Text("Appearance").font(.subheadline.weight(.semibold))
                Text(BackgroundPage.name(app.background)).font(.footnote).opacity(0.8)
            }
            .foregroundStyle(.white)
            .padding(Space.m)
        }
        .clipShape(Tiles.shape)
        .overlay(Tiles.shape.strokeBorder(.white.opacity(0.25)))
        .contentShape(Tiles.shape)
    }

    private var caption: String? {
        switch section {
        case .connections: facts.connection.map { $0.ok ? "\($0.name) · Connected" : "\($0.name) · Offline" }
        case .rooms: facts.snapshot.map { $0.rooms.prefix(3).joined(separator: ", ") }
        case .spotify: music?.nowPlaying?.title ?? facts.value(.spotify)
        case .household: ListFormatter.localizedString(byJoining: facts.people)
        default: facts.value(section)
        }
    }

    @ViewBuilder private var visual: some View {
        switch section {
        case .connections:
            HStack(alignment: .top) {
                BigFigure(value: "\(facts.devices)", unit: "devices")
                Spacer()
                StatusDot(ok: facts.connection?.ok ?? false)
            }
        case .rooms: BigFigure(value: facts.value(.rooms) ?? "–", unit: "rooms")
        case .calendars: CalendarGlyph()
        case .household: AvatarStack(names: facts.people, size: 46, ring: scheme == .dark ? Color(white: 0.2) : .white)
        case .wall: TabletClock()
        case .cameras:
            if facts.demo {
                Color.clear.overlay { Image("front-door-doorbell").resizable().scaledToFill() }.clipShape(.rect(cornerRadius: Radius.inside(padding: Space.m), style: .continuous))
            } else {
                IconWell(symbol: "video")
            }
        case .spotify:
            if let playing = music?.nowPlaying {
                ArtworkView(address: playing.artwork, radius: 10).frame(width: 64, height: 64).shadow(color: .black.opacity(0.2), radius: 8, y: 4)
            } else {
                IconWell(symbol: "music.note")
            }
        default: IconWell(symbol: section.line)
        }
    }
}

private struct BigFigure: View {
    let value: String
    let unit: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
            Text(value).font(.system(size: 40, weight: .bold)).contentTransition(.numericText())
            Text(unit).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

/// A symbol in a soft disc, as the dashboard's tiles hold theirs.
private struct IconWell: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 21))
            .frame(width: 48, height: 48)
            .background(Color.primary.opacity(0.07), in: .circle)
    }
}

private struct StatusDot: View {
    let ok: Bool
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let tint = ok ? Color(hex: "#34c37a") : Color.warm
        Circle().fill(tint).frame(width: 10, height: 10)
            .background(Circle().fill(tint.opacity(0.35)).scaleEffect(pulse ? 2.4 : 1).opacity(pulse ? 0 : 1))
            .padding(Space.xxs)
            .onAppear { if !reduced { withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { pulse = true } } }
            .accessibilityLabel(ok ? "Connected" : "Offline")
    }
}

/// Today's date as a calendar page.
private struct CalendarGlyph: View {
    var body: some View {
        VStack(alignment: .leading, spacing: -4) {
            Text(Date.now, format: .dateTime.weekday(.wide)).font(.footnote.weight(.semibold)).foregroundStyle(Color.warm).textCase(.uppercase)
            Text(Date.now, format: .dateTime.day()).font(.system(size: 44, weight: .bold))
        }
    }
}

/// The wall tablet's resting clock on a tiny dark screen.
private struct TabletClock: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date, format: .dateTime.hour().minute())
                .font(.system(size: 26, weight: .thin))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(width: 112, height: 70)
                .background(LinearGradient(colors: [Color(hex: "#23262c"), Color(hex: "#111215")], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 3))
        }
    }
}

/// Three glass tiles, one lit in the accent, as the dashboard looks on the chosen background.
private struct MiniDashboard: View {
    @AppStorage(Accent.key) private var accent = Accent.neutral

    var body: some View {
        let tile = RoundedRectangle(cornerRadius: 10, style: .continuous)
        HStack(spacing: 6) {
            tile.fill(TileTone.litGradient(accent.color ?? .tile(nil))).overlay(alignment: .topLeading) { Image(systemName: "lightbulb.fill").font(.caption).foregroundStyle(Color.litInk).padding(6) }
            tile.fill(.ultraThinMaterial).overlay(alignment: .topLeading) { Image(systemName: "lock").font(.caption).padding(6) }
            tile.fill(.ultraThinMaterial).overlay(alignment: .topLeading) { Image(systemName: "fan").font(.caption).padding(6) }
        }
        .frame(width: 150, height: 46)
        .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
        .accessibilityHidden(true)
    }
}

/// Direction 2's Appearance: a live preview of the app, the backgrounds as a grid of thumbnails, and theme and accent in one tile.
struct TileAppearance: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var size
    @AppStorage("theme") private var theme = ThemePreference.system
    @AppStorage(Accent.key) private var accent = Accent.neutral

    var body: some View {
        let wide = size == .regular
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                LivePreview(background: app.background).frame(height: wide ? 280 : 176)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: wide ? 104 : 70), spacing: Space.s, alignment: .top)], spacing: Space.m) {
                    ForEach(BackgroundOption.choices(dark: scheme == .dark)) { option in
                        let chosen = option.matches(app.background)
                        Button { app.pick(option) } label: {
                            VStack(spacing: Space.xs) {
                                BackgroundPreview(background: option.background)
                                    .aspectRatio(3 / 4, contentMode: .fill)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(.rect(cornerRadius: 16, style: .continuous))
                                    .overlay(alignment: .bottomTrailing) {
                                        if chosen {
                                            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.black).frame(width: 24, height: 24).background(.white, in: .circle).padding(Space.xs).transition(.scale.combined(with: .opacity))
                                        }
                                    }
                                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(chosen ? Color.white : Color.white.opacity(0.2), lineWidth: chosen ? 3 : 1))
                                Text(option.name).font(.footnote.weight(chosen ? .semibold : .regular))
                            }
                            .contentShape(.rect)
                        }
                        .accessibilityLabel(option.name)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                .padding(Space.m)
                .tileSurface(.rest)
                VStack(alignment: .leading, spacing: Space.s) {
                    Picker("Theme", selection: $theme) {
                        ForEach([ThemePreference.light, .dark, .system]) { Text($0 == .system ? "Auto" : $0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    AccentRow(accent: $accent, size: 28)
                }
                .padding(Space.m)
                .tileSurface(.rest)
            }
            .buttonStyle(.plain)
            .animation(Motion.snappy, value: app.background)
            .frame(maxWidth: 760)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity)
        }
        .background { Wallpaper(background: app.background, photo: app.photo) }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        .calmChange(theme)
        .calmChange(accent)
    }
}

/// The dashboard in miniature on the current background: a greeting and a row of tiles, one lit in the accent.
private struct LivePreview: View {
    let background: SyncedBackground
    @AppStorage(Accent.key) private var accent = Accent.neutral

    var body: some View {
        let tile = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack(alignment: .topLeading) {
            BackgroundPreview(background: background, dashboard: false)
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Good afternoon").font(.title2.bold()).foregroundStyle(.white).shadow(color: .black.opacity(0.2), radius: 6)
                HStack(spacing: Space.xs) {
                    tile.fill(TileTone.litGradient(accent.color ?? .tile(nil))).overlay(alignment: .bottomLeading) { label("Pendants", "On", ink: .litInk) }
                    tile.fill(.regularMaterial).overlay(alignment: .bottomLeading) { label("Front door", "Locked", ink: .primary) }
                    tile.fill(.regularMaterial).overlay(alignment: .bottomLeading) { label("Fan", "Off", ink: .primary) }
                }
                .frame(height: 84)
                .frame(maxWidth: 420)
            }
            .padding(Space.l)
        }
        .clipShape(Tiles.shape)
        .overlay(Tiles.shape.strokeBorder(.white.opacity(0.25)))
        .shadow(color: .black.opacity(0.15), radius: 16, y: 8)
        .accessibilityHidden(true)
    }

    private func label(_ title: String, _ state: String, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(state).font(.subheadline.bold())
            Text(title).font(.caption2).opacity(0.7)
        }
        .foregroundStyle(ink)
        .padding(Space.s)
    }
}
