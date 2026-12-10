import SwiftUI

/// Direction 1: Settings on the wallpaper like every other tab, as a home header over a few frosted cards of quiet rows.
struct GlassSettings: View {
    let groups: [SettingsGroup]
    let facts: SettingsFacts
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                header
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(group.title).font(.title3.weight(.semibold)).padding(.horizontal, Space.xxs).onBackground().accessibilityAddTraits(.isHeader)
                        GlassCard {
                            ForEach(group.items) { item in
                                NavigationLink(value: item) { GlassRow(symbol: item.line, title: item.title, value: facts.value(item)) }
                            }
                        }
                    }
                }
                if let account = app.account {
                    GlassCard {
                        NavigationLink(value: SettingsSection.account) {
                            HStack(spacing: Space.s) {
                                Avatar(name: account.name).frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(account.name)
                                    Text(account.email).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: Space.s)
                                GlassChevron()
                            }
                            .glassRowInsets()
                        }
                    }
                }
                Text("Hearth \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                    .frame(maxWidth: .infinity)
                    .onBackground()
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 640)
            .padding(.horizontal, Space.m)
            .padding(.bottom, Space.xl)
            .frame(maxWidth: .infinity)
        }
        .background { Wallpaper(background: app.background, photo: app.photo) }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(facts.home).font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.7)
                Text(facts.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            NavigationLink(value: SettingsSection.household) {
                AvatarStack(names: facts.people, size: 34, ring: .white.opacity(0.7))
            }
            .accessibilityHint("Opens Household")
        }
        .padding(.top, Space.xxs)
        .padding(.horizontal, Space.xxs)
        .onBackground()
    }
}

/// Rows on one pane of frosted glass, a hairline between each, inset to the text.
struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider().padding(.leading, 58) }
                    row
                }
            }
        }
        .frame(maxWidth: .infinity)
        .panel()
    }
}

struct GlassRow: View {
    let symbol: String
    let title: String
    var value: String?

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .frame(width: 30)
            Text(title)
            Spacer(minLength: Space.s)
            if let value { Text(value).foregroundStyle(.secondary).lineLimit(1).contentTransition(.numericText()) }
            GlassChevron()
        }
        .glassRowInsets()
    }
}

private struct GlassChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
    }
}

extension View {
    fileprivate func glassRowInsets() -> some View {
        padding(.horizontal, Space.m).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(.rect)
    }
}

/// Direction 1's Appearance: the backgrounds as a row of large thumbnails, then theme and accent, over the background itself.
struct GlassAppearance: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @AppStorage("theme") private var theme = ThemePreference.system
    @AppStorage(Accent.key) private var accent = Accent.neutral

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Background").font(.headline).padding(.horizontal, Space.m)
                    ScrollView(.horizontal) {
                        HStack(spacing: Space.s) {
                            ForEach(BackgroundOption.choices(dark: scheme == .dark)) { option in
                                Button { app.pick(option) } label: {
                                    Thumbnail(name: option.name, selected: option.matches(app.background)) { BackgroundPreview(background: option.background) }
                                }
                                .accessibilityAddTraits(option.matches(app.background) ? .isSelected : [])
                            }
                            NavigationLink { BackgroundPage() } label: {
                                Thumbnail(name: "More", selected: false) {
                                    Color.primary.opacity(0.06).overlay { Image(systemName: "photo.on.rectangle").font(.title2).foregroundStyle(.secondary) }
                                }
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, Space.m)
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned)
                }
                .padding(.vertical, Space.m)
                .panel()

                GlassCard {
                    HStack(spacing: Space.m) {
                        Text("Theme")
                        Spacer(minLength: 0)
                        Picker("Theme", selection: $theme) {
                            ForEach([ThemePreference.light, .dark, .system]) { Text($0 == .system ? "Auto" : $0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                    .padding(.horizontal, Space.m)
                    .frame(minHeight: 60)
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("Accent")
                        AccentRow(accent: $accent, size: 28)
                    }
                    .padding(Space.m)
                }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 640)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.m)
            .frame(maxWidth: .infinity)
        }
        .background { Wallpaper(background: app.background, photo: app.photo).animation(Motion.gentle, value: app.background) }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        .calmChange(theme)
        .calmChange(accent)
    }
}

/// A background at the size of a small phone screen, over its name, ringed when it is the current one.
private struct Thumbnail<Preview: View>: View {
    let name: String
    let selected: Bool
    @ViewBuilder var preview: Preview
    @ScaledMetric(relativeTo: .body) private var base = 104.0
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        let width = size == .regular ? base * 1.18 : base
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: Space.xs) {
            Color.clear
                .frame(width: width, height: width * 1.42)
                .overlay { preview }
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.1)))
                .padding(4)
                .overlay { if selected { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.primary, lineWidth: 2.5) } }
                .shadow(color: .black.opacity(selected ? 0.18 : 0.08), radius: selected ? 12 : 6, y: 4)
            Text(name).font(.footnote.weight(selected ? .semibold : .regular)).foregroundStyle(selected ? .primary : .secondary)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }
}

/// Every accent as a dot, the chosen one ringed. Neutral is ink.
struct AccentRow: View {
    @Binding var accent: Accent
    var size: CGFloat = 26

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Accent.allCases) { option in
                let chosen = accent == option
                Button { Haptics.tick(); accent = option } label: {
                    Circle()
                        .fill((option.color ?? .primary).gradient)
                        .frame(width: size, height: size)
                        .padding(4)
                        .overlay(Circle().strokeBorder(option.color ?? .primary, lineWidth: chosen ? 2 : 0))
                        .scaleEffect(chosen ? 1 : 0.9)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .animation(Motion.snappy, value: accent)
    }
}
