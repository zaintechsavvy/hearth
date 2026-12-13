import SwiftUI

/// Signed out: a short tour of how Hearth works, a background, the welcome with its two ways in, then signing in or
/// creating an account. Skipping the tour skips the background too, which Appearance keeps. The demo home needs neither. `-welcome signin` opens on signing in.
struct OnboardingView: View {
    enum Step { case tour, background, welcome, signIn }

    @State private var step: Step = UserDefaults.standard.string(forKey: "welcome") == "signin" ? .signIn : .tour

    var body: some View {
        ZStack {
            switch step {
            case .tour:
                TourView(skip: { go(.welcome) }) { go(.background) }
            case .background:
                BackgroundStep { go(.welcome) }
            case .welcome:
                WelcomeStep { go(.signIn) }
            case .signIn:
                SignInView { go(.welcome) }
            }
        }
        .environment(\.veiled, true)
        .background { OnboardingBackdrop() }
    }

    private func go(_ next: Step) {
        withAnimation(.smooth(duration: 0.45)) { step = next }
    }
}

/// Three of the Appearance presets on glass over the background they choose, which stays on this device until signing in saves it.
private struct BackgroundStep: View {
    let done: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let options = BackgroundOption.choices(dark: scheme == .dark).filter { ["lake", "studio", "slate"].contains($0.id) }
        let regular = sizeClass == .regular
        VStack(spacing: regular ? Space.xl : Space.l) {
            Spacer(minLength: 0)
            VStack(spacing: regular ? Space.s : Space.xs) {
                Text("Choose a background").font(regular ? .largeTitle.weight(.medium) : .title.weight(.medium)).accessibilityAddTraits(.isHeader)
                Text("You can change it later in Settings.").font(regular ? .title3 : .body).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .onBackground()
            HStack(spacing: regular ? Space.l : Space.s) {
                ForEach(options) { option in
                    Button { app.pick(option) } label: {
                        Thumbnail(name: option.name, selected: option.matches(app.background)) { BackgroundPreview(background: option.background) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option.matches(app.background) ? .isSelected : [])
                }
            }
            .dynamicTypeSize(regular ? .xxxLarge ... .accessibility5 : .xSmall ... .accessibility5)
            .padding(regular ? Space.xl : Space.l)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.large))
            Spacer(minLength: 0)
            Button { Haptics.tap(); done() } label: { Text("Continue").onboardingButton() }
                .buttonStyle(.plain)
                .frame(maxWidth: 400)
                .accessibilityIdentifier("backgroundContinue")
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, regular ? Space.xl : Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// What Hearth is, then the two ways in.
private struct WelcomeStep: View {
    let signIn: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ScaledMetric(relativeTo: .largeTitle) private var hero = 56.0
    @State private var shown = false

    private var regular: Bool { sizeClass == .regular }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: Space.xxl)
            VStack(spacing: regular ? Space.l : Space.m) {
                HearthMark()
                    .stroke(.primary, style: StrokeStyle(lineWidth: regular ? 8 : 5.5, lineJoin: .round))
                    .frame(width: regular ? 72 : 50, height: regular ? 75 : 52)
                    .accessibilityHidden(true)
                VStack(spacing: regular ? Space.s : Space.xs) {
                    Text("Hearth").font(regular ? .system(size: hero, weight: .medium) : .largeTitle.weight(.medium)).accessibilityAddTraits(.isHeader)
                    Text("Your home, calm and at hand").font(regular ? .title2 : .title3).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
            }
            .opacity(shown ? 1 : 0)
            Spacer(minLength: Space.xxl)
            Spacer(minLength: Space.xxl)
            VStack(spacing: Space.l) {
                VStack(spacing: Space.xs) {
                    Button { Haptics.tap(); signIn() } label: { Text("Sign in").onboardingButton() }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("welcomeSignIn")
                        .accessibilityHint("Sign in or create an account to connect your home")
                    caption("Sign in or create an account to connect your home")
                }
                VStack(spacing: Space.xs) {
                    Button { Haptics.tap(); app.startDemo() } label: {
                        Text("Try the demo home").font(regular ? .title3.weight(.semibold) : .body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: regular ? 60 : 52)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .accessibilityIdentifier("tryDemo")
                    .accessibilityHint("Explore with sample devices, no account needed")
                    caption("Explore with sample devices, no account needed")
                }
            }
            .frame(maxWidth: 400)
            .opacity(shown ? 1 : 0)
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, regular ? Space.xl : Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onBackground()
        .onAppear { withAnimation(.smooth(duration: 0.7)) { shown = true } }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(regular ? .subheadline : .footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).accessibilityHidden(true)
    }
}
