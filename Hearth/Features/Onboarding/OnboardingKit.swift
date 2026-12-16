import SwiftUI

/// The wash every onboarding screen sits on: the chosen background, the Lake until one is chosen, blurred and veiled as Settings is.
struct OnboardingBackdrop: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Wallpaper(background: app.background, photo: app.photo, blur: Backdrop.settingsBlur)
            .overlay((scheme == .dark ? Color.black.opacity(0.22) : Color.white.opacity(0.6)).ignoresSafeArea())
            .animation(Motion.gentle, value: app.background)
            .allowsHitTesting(false)
    }
}

/// One onboarding screen: its card centred in a scroll view at least the screen's height, with a glass back button above
/// it when there is somewhere to go back to.
struct OnboardingPage<Content: View>: View {
    var back: (() -> Void)?
    @ViewBuilder var content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: Space.l)
                content
                Spacer(minLength: Space.l)
            }
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, 20)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top, spacing: 0) {
            ZStack {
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
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.leading, Space.m)
            .padding(.top, Space.xs)
        }
    }
}

/// A step's glass card: an optional symbol, a title, a line on what the step is for, then the step itself.
struct OnboardingCard<Content: View>: View {
    let title: String
    var detail: String?
    var symbol: String?
    var width: CGFloat = 460
    @ViewBuilder var content: Content
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let regular = sizeClass == .regular
        VStack(alignment: .leading, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.xs) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(.secondary).padding(.bottom, Space.xs).accessibilityHidden(true)
                }
                Text(title).font(.title.weight(.medium)).contentTransition(.opacity).accessibilityAddTraits(.isHeader)
                if let detail {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).contentTransition(.opacity)
                }
            }
            content
        }
        .dynamicTypeSize(regular ? .xLarge ... .accessibility5 : .xSmall ... .accessibility5)
        .padding(regular ? Space.xl : Space.l)
        .frame(maxWidth: regular ? width * 1.2 : width, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.large))
    }
}

extension View {
    /// The onboarding's one prominent button: ink on a capsule, in the label colour, taller with larger type on iPad.
    func onboardingButton() -> some View { modifier(OnboardingButton()) }

    func fieldBox() -> some View { modifier(GlassField()) }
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

/// A text field on a glass card: near white in light, a faint lift in dark, with a hairline edge.
private struct GlassField: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
        content
            .padding(.horizontal, 16)
            .frame(minHeight: sizeClass == .regular ? 56 : 50)
            .background(shape.fill(scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.75)))
            .overlay(shape.strokeBorder(.primary.opacity(0.1)))
    }
}

/// A labelled field on an onboarding card.
struct OnboardingField: View {
    let title: String
    @Binding var text: String
    var content: UITextContentType?
    var keyboard: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization = .never

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium))
            TextField("", text: $text)
                .textContentType(content)
                .keyboardType(keyboard)
                .textInputAutocapitalization(capitalization)
                .autocorrectionDisabled()
                .accessibilityLabel(title)
                .fieldBox()
        }
    }
}

/// The quiet way past a step.
struct OnboardingLater: View {
    var title = "Later"
    let action: () -> Void

    var body: some View {
        Button(title) { Haptics.tap(); action() }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier("onboardingLater")
    }
}
