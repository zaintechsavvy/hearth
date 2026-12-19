import SwiftUI

/// The wash every onboarding screen sits on: the chosen background, the Lake until one is chosen, blurred and veiled as Settings is.
struct OnboardingBackdrop: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Wallpaper(background: app.background, photo: app.photo, blur: Backdrop.settingsBlur)
            .overlay((scheme == .dark ? Color.black.opacity(0.16) : Color.white.opacity(0.15)).ignoresSafeArea())
            .animation(Motion.gentle, value: app.background)
            .allowsHitTesting(false)
    }
}

/// Where a setup step sits among the steps this account will see, drawn as dots in the top bar.
struct OnboardingProgress: Equatable {
    let index: Int
    let count: Int
}

extension EnvironmentValues {
    /// Set by the first run around its steps; the welcome, server and sign-in screens leave it unset and show no dots.
    @Entry var onboardingProgress: OnboardingProgress?
}

/// A button in a page's footer.
struct OnboardingAction {
    let title: String
    let id: String
    var enabled = true
    var hint: String?
    /// Set before a secondary's title, which then reads as the row's action: "New to Hearth? Create an account".
    var prompt: String?
    let action: () -> Void
}

enum OnboardingSymbol {
    case mark
    case system(String)
}

/// Every onboarding screen: a fixed top bar with the back button and progress, the symbol, title and subtitle at the same
/// height on every step, the step's content under them, and the primary button pinned above the keyboard or the home
/// indicator with a secondary text button, or the space for one, beneath it so the primary never moves between steps.
/// The content fades out above the buttons rather than passing under them, so they sit on the backdrop alone.
struct OnboardingPage<Content: View>: View {
    let symbol: OnboardingSymbol
    let title: String
    let subtitle: String
    var back: (() -> Void)?
    var wide = false
    let primary: OnboardingAction
    var secondary: OnboardingAction?
    @ViewBuilder var content: Content
    @Environment(\.onboardingProgress) private var progress
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var regular: Bool { sizeClass == .regular }
    private var column: CGFloat { regular ? 480 : .infinity }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: regular ? Space.xl : Space.l) {
                    header.frame(maxWidth: column)
                    content.frame(maxWidth: wide && regular ? 680 : column)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Space.l)
                .padding(.top, regular ? Space.xxl : Space.m)
                .padding(.bottom, Space.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Space.l)
                }
                .ignoresSafeArea(edges: .top)
            }
            .safeAreaBar(edge: .top, spacing: 0) { topBar }
            footer
        }
        .environment(\.colorScheme, .dark)
    }

    private var topBar: some View {
        ZStack {
            if let progress, progress.count > 1 {
                HStack(spacing: Space.xs) {
                    ForEach(0..<progress.count, id: \.self) { index in
                        Circle().fill(.primary.opacity(index == progress.index ? 0.9 : 0.2)).frame(width: 7, height: 7)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Step \(progress.index + 1) of \(progress.count)")
            }
            if let back {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    back()
                } label: {
                    Image(systemName: "chevron.left").font(.title3.weight(.medium)).frame(width: 32, height: 32)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("onboardingBack")
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: 48)
        .padding(.horizontal, Space.m)
        .padding(.top, Space.xs)
    }

    private var header: some View {
        VStack(spacing: Space.m) {
            Group {
                switch symbol {
                case .mark:
                    Image("HearthBrandMarkLight").resizable().scaledToFit().frame(width: 56, height: 56)
                case .system(let name):
                    Image(systemName: name).font(.system(size: regular ? 48 : 42, weight: .light))
                }
            }
            .frame(width: 64, height: 56)
            .accessibilityHidden(true)
            VStack(spacing: Space.xs) {
                Group {
                    if case .mark = symbol {
                        Image("HearthWordmark").renderingMode(.template).resizable().scaledToFit()
                            .frame(height: regular ? 40 : 34)
                            .accessibilityLabel(title)
                    } else {
                        Text(title)
                            .font(regular ? .title.weight(.semibold) : .title2.weight(.semibold))
                            .contentTransition(.opacity)
                    }
                }
                .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(regular ? .title3 : .body)
                    .foregroundStyle(.primary.opacity(0.7))
                    .contentTransition(.opacity)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        VStack(spacing: Space.xxs) {
            Button(action: primary.action) {
                Text(primary.title).contentTransition(.opacity).onboardingButton()
            }
            .buttonStyle(.plain)
            .opacity(primary.enabled ? 1 : 0.4)
            .disabled(!primary.enabled)
            .accessibilityIdentifier(primary.id)
            .accessibilityHint(primary.hint ?? "")
            Group {
                if let secondary {
                    Button { Haptics.tap(); secondary.action() } label: {
                        if let prompt = secondary.prompt {
                            Text("\(Text(prompt).foregroundStyle(.primary.opacity(0.7))) \(Text(secondary.title).fontWeight(.semibold).foregroundStyle(.primary))")
                                .contentTransition(.opacity)
                        } else {
                            Text(secondary.title).foregroundStyle(.primary.opacity(0.85))
                        }
                    }
                    .font(regular ? .title3 : .body)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
                    .disabled(!secondary.enabled)
                    .accessibilityIdentifier(secondary.id)
                    .accessibilityHint(secondary.hint ?? "")
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            }
            .frame(height: regular ? 52 : 44)
        }
        .frame(maxWidth: column)
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.xs)
        .frame(maxWidth: .infinity)
    }
}

extension View {
    /// The onboarding's one prominent button: ink on a capsule, in the label colour, taller with larger type on iPad.
    func onboardingButton() -> some View { modifier(OnboardingButton()) }

    /// The inset and height of a field or a one-line row in an onboarding group.
    func onboardingRow() -> some View { modifier(OnboardingRowFrame()) }
}

private struct OnboardingButton: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content
            .font(sizeClass == .regular ? .title3.weight(.semibold) : .body.weight(.semibold))
            .foregroundStyle(Color(uiColor: .systemBackground))
            .frame(maxWidth: .infinity, minHeight: sizeClass == .regular ? 60 : 52)
            .background(Capsule().fill(Color(uiColor: .label)))
            .contentShape(.capsule)
    }
}

private struct OnboardingRowFrame: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Space.m)
            .frame(maxWidth: .infinity, minHeight: sizeClass == .regular ? 56 : 52, alignment: .leading)
    }
}

/// A step's fields or rows in one glass panel, divided by hairlines.
struct OnboardingGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider().padding(.leading, Space.m) }
                    row
                }
            }
        }
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
    }
}

/// A text field in an onboarding group, its title as the placeholder and the accessibility label.
struct OnboardingField: View {
    let title: String
    @Binding var text: String
    var content: UITextContentType?
    var keyboard: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization = .never

    var body: some View {
        TextField(title, text: $text)
            .textContentType(content)
            .keyboardType(keyboard)
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled()
            .accessibilityLabel(title)
            .onboardingRow()
    }
}

/// A row in an onboarding group: a symbol, a title, a line under it, and a chevron when it opens something or a check
/// when it is the one chosen.
struct OnboardingRow: View {
    enum Accessory { case chevron, check }

    let symbol: String
    let title: String
    var detail: String?
    var accessory: Accessory?

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.secondary).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            switch accessory {
            case .chevron?: Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            case .check?: Image(systemName: "checkmark").font(.body.weight(.semibold))
            case nil: EmptyView()
            }
        }
        .padding(.vertical, Space.s)
        .onboardingRow()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A footnote under an onboarding group, in red with a symbol when it is an error.
struct OnboardingNote: View {
    let text: String
    var error = false

    init(_ text: String, error: Bool = false) {
        self.text = text
        self.error = error
    }

    var body: some View {
        Group {
            if error { Label(text, systemImage: "exclamationmark.circle").foregroundStyle(.red) } else { Text(text).foregroundStyle(.primary.opacity(0.7)) }
        }
        .font(.footnote)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.m)
        .transition(.opacity)
    }
}

extension AnyTransition {
    /// A step arriving: a short slide in the direction of travel under a crossfade, or a plain fade under Reduce Motion.
    @MainActor static func onboarding(forward: Bool) -> AnyTransition {
        guard !UIAccessibility.isReduceMotionEnabled else { return .opacity }
        let distance: CGFloat = forward ? 28 : -28
        return .asymmetric(insertion: .opacity.combined(with: .offset(x: distance)), removal: .opacity.combined(with: .offset(x: -distance)))
    }
}

extension Animation {
    @MainActor static var onboardingStep: Animation { Motion.reduced(.smooth(duration: 0.4)) }
}
