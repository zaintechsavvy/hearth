import SwiftUI

private struct CalmChange<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View { content.animation(reduced ? .easeInOut(duration: 0.2) : Motion.spring, value: value) }
}

extension View {
    /// Rows that appear, go, or change with `value` do so calmly rather than cutting.
    func calmChange(_ value: some Equatable) -> some View { modifier(CalmChange(value: value)) }
}

/// The system switch in the accent, or in system green for the neutral accent, whose ink would hide the white knob in dark mode.
struct SettingsSwitch: ToggleStyle {
    let tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).tint(tint ?? .green)
    }
}

/// A name over a quieter line, such as an address or an email.
struct TwoLine: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if let detail, !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
        }
    }
}

/// Settings on the wallpaper, like the other tabs: a native `Form` whose rows sit on frosted glass in one centred column.
struct GlassForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form { content.glassRows() }.glassBackdrop()
    }
}

extension View {
    /// Frosted glass under every row of a `Form` or `List`, unless a row sets its own.
    func glassRows() -> some View { listRowBackground(Rectangle().fill(.regularMaterial)) }

    /// A `Form`, `List` or `ScrollView` on the wallpaper, its content held to a readable column on a wide screen.
    func glassBackdrop() -> some View { modifier(GlassBackdrop()) }
}

private struct GlassBackdrop: ViewModifier {
    @Environment(AppModel.self) private var app
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .contentMargins(.horizontal, max(Space.m, (width - SettingsColumn.width) / 2), for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background { Wallpaper(background: app.background, photo: app.photo).animation(Motion.gentle, value: app.background) }
    }
}

enum SettingsColumn {
    static let width: CGFloat = 680
}

extension View {
    /// A page's title in the bar, in the ink that reads on the wallpaper rather than the system's.
    func glassTitle(_ title: String) -> some View { modifier(GlassTitle(title: title)) }
}

private struct GlassTitle: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Text(title).font(.headline).lineLimit(1).onBackground().accessibilityAddTraits(.isHeader) }
            }
    }
}

/// The ink for words set straight on the wallpaper: white over a dark one, the page's own ink over a light one.
private struct WallpaperInk: ViewModifier {
    var secondary = false
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let onDark = Wallpaper.isDark(app.background, scheme: scheme)
        let ink = onDark ? Color.white : Color(uiColor: .label)
        content.foregroundColor(secondary ? ink.opacity(onDark ? 0.72 : 0.6) : ink).shadow(color: .black.opacity(onDark ? 0.18 : 0), radius: 6, y: 1)
    }
}

/// A group's name over its card, set on the wallpaper as the other tabs title their sections.
struct GlassHeader: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.title3.weight(.semibold)).textCase(nil).modifier(WallpaperInk()).accessibilityAddTraits(.isHeader)
    }
}

/// A short note under a card, on the wallpaper.
struct GlassFooter: View {
    let text: String
    var color: Color?

    init(_ text: String, color: Color? = nil) {
        self.text = text
        self.color = color
    }

    var body: some View {
        if let color { Text(text).font(.footnote).foregroundColor(color) } else { Text(text).font(.footnote).modifier(WallpaperInk(secondary: true)) }
    }
}

/// How a connection is doing: live, still connecting, or not answering.
enum ConnectionHealth: Equatable {
    case live, connecting, down

    @MainActor static func of(_ status: IntegrationStatus?, in store: HomeStore) -> ConnectionHealth {
        guard let status else { return .connecting }
        if !status.ok || store.loadError != nil { return .down }
        return store.live ? .live : .connecting
    }

    var color: Color {
        switch self {
        case .live: Color(hex: "#34c37a")
        case .connecting: Color(hex: "#f0a43c")
        case .down: Color(hex: "#ec4b4b")
        }
    }

    var label: String {
        switch self {
        case .live: "Connected"
        case .connecting: "Connecting"
        case .down: "Not Responding"
        }
    }
}

/// A connection's health as a dot, softly pulsing while it is live.
struct StatusDot: View {
    let health: ConnectionHealth
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Circle()
            .fill(health.color)
            .frame(width: 8, height: 8)
            .background {
                if health == .live, !reduced {
                    Circle().fill(health.color.opacity(0.4)).scaleEffect(pulse ? 2.6 : 1).opacity(pulse ? 0 : 1)
                }
            }
            .animation(Motion.fade, value: health)
            .onAppear { withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { pulse = true } }
            .accessibilityLabel(health.label)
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

/// A red button that asks first, with the confirm button named for what it does.
struct DestructiveButton: View {
    let title: String
    let question: String
    var message: String?
    var confirm: String?
    let action: () async -> Void
    @State private var asking = false
    @State private var busy = false

    var body: some View {
        Button(title, role: .destructive) { Haptics.tap(); asking = true }
            .disabled(busy)
            .confirmationDialog(question, isPresented: $asking, titleVisibility: .visible) {
                Button(confirm ?? title, role: .destructive) {
                    busy = true
                    Task { await action(); busy = false }
                }
            } message: {
                if let message { Text(message) }
            }
    }
}

/// One thing in a list, such as a connection or a camera: what is known about it, and a way to remove it.
struct ItemPage: View {
    let title: String
    let facts: [(String, String)]
    let remove: String
    var message: String?
    let action: () async -> Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GlassForm {
            Section {
                ForEach(facts, id: \.0) { fact in LabeledContent(fact.0) { Text(fact.1).textSelection(.enabled) } }
            }
            Section {
                DestructiveButton(title: remove, question: "\(remove.split(separator: " ").first ?? "Remove") \(title)?", message: message) {
                    if await action() { dismiss() }
                }
            }
            ErrorSection()
        }
        .glassTitle(title)
    }
}

/// The model's last error, as a section of its own.
struct ErrorSection: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        if let error = model.error {
            Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
        }
    }
}

/// A row that adds something, in the accent, as Mail's Add Account.
struct AddRow: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Label(title, systemImage: "plus") }
    }
}

/// A value as the JSON object a settings change sends.
func jsonBody(_ value: some Encodable) -> [String: JSONValue] {
    guard let data = try? JSONEncoder().encode(value), let body = try? JSONDecoder().decode([String: JSONValue].self, from: data) else { return [:] }
    return body
}

enum SettingsInk {
    static let hairline = Color.primary.opacity(0.08)
    static let muted = Color.primary.opacity(0.58)
    static let well = Color.primary.opacity(0.06)
}

/// A page of panels for a screen not built as a `Form`. The navigation bar carries its title, so only its line and action show.
struct SettingsPage<Action: View, Content: View>: View {
    let title: String
    var description: String?
    @ViewBuilder var action: Action
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                if let description { Text(description).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).onBackground() }
                Spacer(minLength: 0)
                action
            }
            .padding(.horizontal, 20)
            VStack(alignment: .leading, spacing: 20) { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SettingsPage where Action == EmptyView {
    init(title: String, description: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, description: description, action: { EmptyView() }, content: content)
    }
}

/// One pane of glass holding rows, each after the first set off by a hairline.
struct SettingsPanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { Rows { content } }
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
    }
}

private struct Rows<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Group(subviews: content) { rows in
            ForEach(rows) { row in
                if row.id != rows.first?.id { SettingsInk.hairline.frame(height: 1) }
                row
            }
        }
    }
}

/// A row's padding, roomier on a wide screen, as `.row` is.
struct RowInsets: ViewModifier {
    @Environment(\.horizontalSizeClass) private var size

    func body(content: Content) -> some View {
        let wide = size == .regular
        content
            .padding(.horizontal, wide ? 20 : 16)
            .padding(.vertical, wide ? 16 : 12)
            .frame(maxWidth: .infinity, minHeight: wide ? 72 : 64, alignment: .leading)
    }
}

extension View {
    func rowInsets() -> some View { modifier(RowInsets()) }
}

/// A row's title over a line on what it does.
struct RowText: View {
    let title: String
    var meta: String?
    var metaColor: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.callout.weight(.medium))
            if let meta { Text(meta).font(.subheadline).foregroundStyle(metaColor ?? .secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A setting as the web lays one out: an optional icon, the words, and its controls on the right.
struct PanelRow<Actions: View>: View {
    var icon: String?
    let title: String
    var meta: String?
    var metaColor: Color?
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 16) {
            if let icon { Image(systemName: icon).font(.system(size: 18, weight: .light)).foregroundStyle(.secondary).frame(width: 22) }
            RowText(title: title, meta: meta, metaColor: metaColor)
            HStack(spacing: 8) { actions }.fixedSize()
        }
        .rowInsets()
    }
}

extension PanelRow where Actions == EmptyView {
    init(icon: String? = nil, title: String, meta: String? = nil) { self.init(icon: icon, title: title, meta: meta) { EmptyView() } }
}

/// A row whose controls sit under its words and span the row, as `.row.stacked` does.
struct StackedRow<Content: View>: View {
    var title: String?
    var meta: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title { RowText(title: title, meta: meta) }
            content
        }
        .rowInsets()
    }
}

/// The web's segmented control: a quiet track with a raised highlight that glides to the choice.
struct SegmentedChoice<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    var fill = false
    @Namespace private var glide
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        let dark = scheme == .dark
        let fill = fill || size == .compact
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, label in
                let chosen = value == selection
                Button {
                    Haptics.tick()
                    withAnimation(reduced ? .easeInOut(duration: 0.2) : Motion.snappy) { selection = value }
                } label: {
                    Text(label)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(chosen ? Color.primary : SettingsInk.muted)
                        .padding(.horizontal, size == .compact ? 8 : 12)
                        .frame(maxWidth: fill ? .infinity : nil, minHeight: 36)
                        .background {
                            if chosen {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(dark ? Color.white.opacity(0.14) : .white)
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(dark ? 0.1 : 0.08)))
                                    .shadow(color: .black.opacity(dark ? 0.2 : 0.06), radius: 1.5, y: 1)
                                    .matchedGeometryEffect(id: "chosen", in: glide)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(dark ? Color.white.opacity(0.07) : Color.white.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(dark ? 0.1 : 0.09)))
        .opacity(enabled ? 1 : 0.55)
    }
}

/// The web's buttons: primary ink, secondary on the glass, ghost for quiet actions, and danger.
struct SettingsButton: ButtonStyle {
    enum Kind { case primary, secondary, ghost, danger }
    var kind = Kind.secondary
    var small = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(foreground(dark))
            .padding(.horizontal, small ? 12 : 16)
            .frame(minHeight: small ? 36 : 44)
            .background {
                switch kind {
                case .primary: shape.fill(Color.primary)
                case .secondary, .danger:
                    shape.fill(enabled ? (dark ? Color.white.opacity(0.08) : .white.opacity(0.85)) : SettingsInk.well)
                        .overlay(shape.strokeBorder(Color.primary.opacity(dark ? 0.12 : 0.1)))
                case .ghost: shape.fill(configuration.isPressed ? SettingsInk.well : .clear)
                }
            }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.reduced(Motion.snappy), value: configuration.isPressed)
    }

    private func foreground(_ dark: Bool) -> Color {
        guard enabled else { return SettingsInk.muted }
        switch kind {
        case .primary: return dark ? .black : .white
        case .secondary: return .primary
        case .ghost: return .secondary
        case .danger: return .red
        }
    }
}

extension ButtonStyle where Self == SettingsButton {
    static func settings(_ kind: SettingsButton.Kind = .secondary, small: Bool = false) -> SettingsButton { SettingsButton(kind: kind, small: small) }
}

/// A slider under its name, with what it is set to on the right.
struct SettingsSlider: View {
    let title: String
    let value: String
    @Binding var amount: Double
    let range: ClosedRange<Double>
    var step = 1.0
    var onCommit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Text(value).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
            }
            Slider(value: $amount, in: range, step: step) { if !$0 { onCommit() } }
        }
    }
}

/// A switch with its words on the left, as the web's labelled Switch.
struct SettingsToggle: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { Text(title).font(.subheadline.weight(.medium)) }
    }
}

/// A tickable item, as the web's Checkbox.
struct CheckToggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { Haptics.tick(); configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(configuration.isOn ? Color.primary : SettingsInk.muted)
                configuration.label.font(.subheadline.weight(.medium)).foregroundStyle(.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// The web's switch: a track in the accent, or ink, with a knob in the page colour, so it reads in dark mode, where the
/// system switch's white knob would vanish into the ink accent. `LabeledContent` is what makes `labelsHidden()` hide its label.
struct InkSwitch: ToggleStyle {
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View { Switch(configuration: configuration, tint: tint) }

    private struct Switch: View {
        let configuration: Configuration
        let tint: Color?
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            LabeledContent {
                Capsule()
                    .fill(configuration.isOn ? AnyShapeStyle(tint ?? .primary) : AnyShapeStyle(Color.primary.opacity(0.16)))
                    .frame(width: 51, height: 31)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(Color(uiColor: .systemBackground)).padding(2.5).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    }
                    .animation(Motion.reduced(Motion.snappy), value: configuration.isOn)
                    .opacity(enabled ? 1 : 0.4)
            } label: {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
            .onTapGesture { if enabled { configuration.isOn.toggle() } }
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
        }
    }
}
