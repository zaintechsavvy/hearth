import SwiftUI

/// Direction 3: Settings on soft paper rather than the photo, set like a page, with a serif home name, plain lists and one accent.
struct EditorialSettings: View {
    let groups: [SettingsGroup]
    let facts: SettingsFacts
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        let wide = size == .regular
        ScrollView {
            VStack(alignment: .leading, spacing: wide ? 44 : 36) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Kicker("Settings")
                    Text(facts.home).font(.system(size: wide ? 52 : 40, weight: .medium, design: .serif)).lineLimit(1).minimumScaleFactor(0.6)
                    NavigationLink(value: SettingsSection.household) {
                        HStack(spacing: Space.xs) {
                            AvatarStack(names: facts.people, size: 24, ring: EditorialPaper.color)
                            Text(facts.summary).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Kicker(group.title, muted: true)
                        EditorialList {
                            ForEach(group.items) { item in
                                NavigationLink(value: item) { EditorialRow(symbol: item.line, title: item.title, value: facts.value(item)) }
                            }
                        }
                    }
                }
                if let account = app.account {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Kicker("Account", muted: true)
                        EditorialList {
                            NavigationLink(value: SettingsSection.account) { EditorialRow(symbol: "person.crop.circle", title: account.name, value: account.email) }
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, Space.l)
            .padding(.top, wide ? Space.xl : Space.m)
            .padding(.bottom, Space.xxl)
            .frame(maxWidth: .infinity)
        }
        .background { EditorialPaper() }
    }
}

/// Warm paper in light mode, warm near-black in dark.
struct EditorialPaper: View {
    static let color = Color(light: "#f6f3ee", dark: "#141312")

    var body: some View { Self.color.ignoresSafeArea() }
}

private extension Color {
    init(light: String, dark: String) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
}

/// The one accent: the person's own, or Hearth's warm orange when they keep neutral.
private struct EditorialAccent: ViewModifier {
    @AppStorage(Accent.key) private var accent = Accent.neutral

    func body(content: Content) -> some View { content.foregroundStyle(accent.color ?? .warm) }
}

/// A small spaced capital label above a title or a list.
private struct Kicker: View {
    let text: String
    var muted = false

    init(_ text: String, muted: Bool = false) {
        self.text = text
        self.muted = muted
    }

    var body: some View {
        let label = Text(text).font(.caption.weight(.semibold)).tracking(1.4).textCase(.uppercase).accessibilityAddTraits(.isHeader)
        if muted { label.foregroundStyle(.secondary) } else { label.modifier(EditorialAccent()) }
    }
}

/// Rows with a hairline above, between and below them, and nothing else.
private struct EditorialList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    row
                    Hairline()
                }
            }
        }
    }
}

private struct Hairline: View {
    @Environment(\.displayScale) private var scale

    var body: some View { Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 1 / scale) }
}

private struct EditorialRow: View {
    let symbol: String
    let title: String
    var value: String?

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol).font(.system(size: 17, weight: .light)).frame(width: 26)
            Text(title)
            Spacer(minLength: Space.s)
            if let value { Text(value).foregroundStyle(.secondary).lineLimit(1) }
            Image(systemName: "chevron.right").font(.caption.weight(.medium)).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(.rect)
    }
}

/// Direction 3's Appearance: the backgrounds as a grid of thumbnails, then theme and accent on a line each.
struct EditorialAppearance: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var size
    @AppStorage("theme") private var theme = ThemePreference.system
    @AppStorage(Accent.key) private var accent = Accent.neutral
    @Namespace private var mark

    var body: some View {
        let wide = size == .regular
        let tint = accent.color ?? .warm
        ScrollView {
            VStack(alignment: .leading, spacing: wide ? 40 : 32) {
                Text("Appearance").font(.system(size: wide ? 44 : 34, weight: .medium, design: .serif))
                VStack(alignment: .leading, spacing: Space.m) {
                    Kicker("Background", muted: true)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: wide ? Space.m : Space.s, alignment: .top), count: 4), spacing: Space.m) {
                        ForEach(BackgroundOption.choices(dark: scheme == .dark)) { option in
                            let chosen = option.matches(app.background)
                            Button { app.pick(option) } label: {
                                VStack(alignment: .leading, spacing: Space.xs) {
                                    BackgroundPreview(background: option.background)
                                        .aspectRatio(3 / 4, contentMode: .fill)
                                        .frame(maxWidth: .infinity)
                                        .clipShape(.rect(cornerRadius: 12, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
                                        .padding(4)
                                        .overlay { if chosen { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(tint, lineWidth: 2) } }
                                    Text(option.name).font(.footnote).foregroundStyle(chosen ? .primary : .secondary).padding(.leading, 4)
                                }
                                .contentShape(.rect)
                            }
                            .accessibilityLabel(option.name)
                            .accessibilityAddTraits(chosen ? .isSelected : [])
                        }
                    }
                }
                VStack(spacing: 0) {
                    Hairline()
                    HStack {
                        Text("Theme")
                        Spacer()
                        HStack(spacing: Space.l) {
                            ForEach([ThemePreference.light, .dark, .system]) { option in
                                let chosen = theme == option
                                Button { Haptics.tick(); theme = option } label: {
                                    Text(option == .system ? "Auto" : option.title)
                                        .fontWeight(chosen ? .semibold : .regular)
                                        .foregroundStyle(chosen ? .primary : .secondary)
                                        .padding(.vertical, Space.xs)
                                        .overlay(alignment: .bottom) {
                                            if chosen { Capsule().fill(tint).frame(height: 2).matchedGeometryEffect(id: "theme", in: mark) }
                                        }
                                        .frame(minHeight: 44)
                                        .contentShape(.rect)
                                }
                                .accessibilityAddTraits(chosen ? .isSelected : [])
                            }
                        }
                    }
                    .frame(minHeight: 60)
                    Hairline()
                    HStack(spacing: Space.l) {
                        Text("Accent")
                        AccentRow(accent: $accent, size: 20)
                    }
                    .frame(minHeight: 60)
                    Hairline()
                }
            }
            .buttonStyle(.plain)
            .animation(Motion.snappy, value: app.background)
            .animation(Motion.snappy, value: theme)
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, Space.l)
            .padding(.bottom, Space.xxl)
            .frame(maxWidth: .infinity)
        }
        .background { EditorialPaper() }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) } }
        .calmChange(accent)
    }
}
