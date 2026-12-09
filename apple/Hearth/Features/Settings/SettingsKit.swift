import SwiftUI

/// The pieces the web's settings are built from (`settings-shell`, `settings-section`, `connections.module.css`, `glass`),
/// so each native section lays out, spaces, and reads like `/settings`.
enum SettingsGlass {
    case pane, panel, surface

    /// Glass over a photo is more solid, so its text reads, as `:root[data-photo] .glass` is on the web.
    func fill(dark: Bool, photo: Bool) -> [Color] {
        switch (self, dark) {
        case (.panel, false): photo ? [.white.opacity(0.76), .white.opacity(0.6)] : [.white.opacity(0.6), .white.opacity(0.34)]
        case (.panel, true): photo ? [Color(hex: "#2f3033").opacity(0.74), Color(hex: "#1a1b1d").opacity(0.66)] : [Color(hex: "#3a3c3f").opacity(0.52), Color(hex: "#1f2022").opacity(0.42)]
        case (_, false): [.white.opacity(0.8), Color(hex: "#f9f9f9").opacity(0.68)]
        case (_, true): [Color(hex: "#2c2d2f").opacity(0.82), Color(hex: "#1a1b1c").opacity(0.74)]
        }
    }

    var radius: CGFloat {
        switch self {
        case .pane: 22
        case .panel: 26
        case .surface: 34
        }
    }
}

private struct GlassBackground: ViewModifier {
    let kind: SettingsGlass
    var radius: CGFloat?
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: radius ?? kind.radius, style: .continuous)
        content
            .clipShape(shape)
            .background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(LinearGradient(colors: kind.fill(dark: dark, photo: app.background.showsPhoto), startPoint: .top, endPoint: .bottom)))
                    .overlay(shape.strokeBorder(.white.opacity(dark ? 0.1 : 0.66), lineWidth: 1))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.14 : 0.95), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.08)), lineWidth: 1))
                    .shadow(color: (dark ? Color.black : Color(hex: "#1c2433")).opacity(dark ? 0.22 : 0.1), radius: 18, y: dark ? 12 : 10)
            }
    }
}

extension View {
    func settingsGlass(_ kind: SettingsGlass, radius: CGFloat? = nil) -> some View { modifier(GlassBackground(kind: kind, radius: radius)) }
}

extension SyncedBackground {
    var showsPhoto: Bool { ["lake", "photo"].contains(wallpaper) }
}

enum SettingsInk {
    static let hairline = Color.primary.opacity(0.08)
    static let muted = Color.primary.opacity(0.58)
    static let well = Color.primary.opacity(0.06)
}

/// A section's heading and the panels under it: its name, a line on what it holds, and an action such as Add beside them.
struct SettingsPage<Action: View, Content: View>: View {
    let title: String
    var description: String?
    @ViewBuilder var action: Action
    @ViewBuilder var content: Content
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title2.weight(.medium)).tracking(-0.6).accessibilityAddTraits(.isHeader)
                    if let description { Text(description).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                action
            }
            .padding(.horizontal, size == .compact && app.background.showsPhoto ? 8 : 0)
            VStack(alignment: .leading, spacing: 12) { content }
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
            .settingsGlass(.panel)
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

/// A setting with a few choices: the words beside the choices, or above them when the row is too narrow.
struct ChoiceRow<Value: Hashable>: View {
    let title: String
    var meta: String?
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                RowText(title: title, meta: meta).frame(minWidth: 220)
                SegmentedChoice(options: options, selection: $selection).fixedSize()
            }
            VStack(alignment: .leading, spacing: 12) {
                RowText(title: title, meta: meta)
                SegmentedChoice(options: options, selection: $selection, fill: true)
            }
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
                    withAnimation(.spring(duration: 0.35, bounce: 0.15)) { selection = value }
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
            .animation(.spring(duration: 0.3), value: configuration.isPressed)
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

/// The web's ConfirmMorph: an action that turns into its own question in place, so a removal takes a second, deliberate tap.
struct ConfirmButton: View {
    let label: String
    let prompt: String
    var confirm: String?
    let action: () async -> Void
    @State private var asking = false
    @State private var busy = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 6) {
            if asking {
                Text(prompt).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).padding(.leading, 12)
                Button(busy ? "\(confirm ?? label)…" : confirm ?? label) {
                    busy = true
                    Task {
                        await action()
                        busy = false
                        withAnimation(.smooth) { asking = false }
                    }
                }
                .foregroundStyle(.red)
                .fontWeight(.semibold)
                .disabled(busy)
                Button("Cancel", systemImage: "xmark") { withAnimation(.smooth) { asking = false } }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 10)
            } else {
                Button(label) { Haptics.tap(); withAnimation(.smooth) { asking = true } }.padding(.horizontal, 12)
            }
        }
        .font(.subheadline.weight(.medium))
        .buttonStyle(.plain)
        .frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(scheme == .dark ? Color.white.opacity(0.1) : .white).shadow(color: .black.opacity(0.06), radius: 1, y: 1))
        .fixedSize()
    }
}

/// A small pill for a state, such as Connected or Guest.
struct SettingsBadge: View {
    enum Tone { case neutral, success, danger, info }
    let text: String
    var tone = Tone.neutral

    var body: some View {
        let color: Color = switch tone {
        case .neutral: .primary
        case .success: .green
        case .danger: .red
        case .info: .blue
        }
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(tone == .neutral ? Color.primary : color)
            .padding(.horizontal, 8)
            .frame(minHeight: 22)
            .background(Capsule().fill(color.opacity(tone == .neutral ? 0.06 : 0.12)))
            .overlay(Capsule().strokeBorder(color.opacity(tone == .neutral ? 0.1 : 0.3)))
    }
}

/// What a panel shows when it holds nothing yet: an icon in a soft well, a title, and a line on how to add one.
struct SettingsEmpty: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(.secondary)
                .frame(width: 48, height: 48)
                .background(Circle().fill(SettingsInk.well))
                .overlay(Circle().strokeBorder(SettingsInk.hairline))
            Text(title).font(.callout.weight(.medium)).padding(.top, 20)
            Text(description).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 300).padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .padding(.horizontal, 20)
    }
}

/// Options most people never change, folded away as the last rows of a panel, or `inline` inside a row.
struct MoreOptions<Content: View>: View {
    var label = "Advanced"
    var inline = false
    @ViewBuilder var content: Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.spring(duration: 0.35, bounce: 0.1)) { open.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(label)
                    if !inline { Spacer() }
                    Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).rotationEffect(.degrees(open ? 180 : 0))
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, inline ? 0 : 20)
                .frame(minHeight: inline ? 36 : 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Shown" : "Hidden")
            if open {
                if inline {
                    VStack(alignment: .leading, spacing: 16) { content }.padding(.top, 12)
                } else {
                    SettingsInk.hairline.frame(height: 1)
                    Rows { content }
                }
            }
        }
    }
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

/// A text field under its label, in the web's rounded well, with a line under it for help or a problem.
struct SettingsField<Field: View>: View {
    let label: String
    var help: String?
    var problem: String?
    @ViewBuilder var field: Field
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline.weight(.medium))
            field
                .textFieldStyle(.plain)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(scheme == .dark ? Color.white.opacity(0.08) : .white.opacity(0.85)))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(problem == nil ? Color.primary.opacity(0.12) : .red.opacity(0.6)))
            if let text = problem ?? help {
                Text(text).font(.footnote).foregroundStyle(problem == nil ? Color.secondary : .red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A notice above or below a panel, as the web's Alert: a tinted box with a title and a line.
struct SettingsNotice: View {
    let title: String
    var text: String?
    var ok = false

    var body: some View {
        let tint: Color = ok ? .green : .red
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle" : "exclamationmark.triangle").foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                if let text { Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(tint.opacity(0.25)))
    }
}

/// The model's last error, as each web section shows "Could not save".
struct SettingsError: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        if let error = model.error { SettingsNotice(title: "Could not save", text: error) }
    }
}

/// A menu that looks like the web's Select: the choice, and a chevron, on the glass.
struct SettingsMenu<Items: View>: View {
    let title: String
    @ViewBuilder var items: Items

    var body: some View {
        Menu {
            items
        } label: {
            HStack(spacing: 8) {
                Text(title).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.settings())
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
/// system switch's white knob would vanish into the ink accent.
struct InkSwitch: ToggleStyle {
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View { Switch(configuration: configuration, tint: tint) }

    private struct Switch: View {
        let configuration: Configuration
        let tint: Color?
        @Environment(\.isEnabled) private var enabled
        @Environment(\.labelsVisibility) private var labels

        var body: some View {
            HStack(spacing: 12) {
                if labels != .hidden {
                    configuration.label
                    Spacer(minLength: 0)
                }
                Capsule()
                    .fill(configuration.isOn ? AnyShapeStyle(tint ?? .primary) : AnyShapeStyle(Color.primary.opacity(0.16)))
                    .frame(width: 51, height: 31)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(Color(uiColor: .systemBackground)).padding(2.5).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    }
                    .animation(.smooth(duration: 0.2), value: configuration.isOn)
                    .opacity(enabled ? 1 : 0.4)
            }
            .contentShape(.rect)
            .onTapGesture { if enabled { configuration.isOn.toggle() } }
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
        }
    }
}
