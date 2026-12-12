import SwiftUI

/// Signed out: a short tour of how Hearth works, a background, the welcome with its two ways in, then signing in or
/// creating an account. The demo home needs neither. `-welcome signin` opens on signing in.
struct OnboardingView: View {
    enum Step { case tour, background, welcome, signIn }

    @Environment(AppModel.self) private var app
    @State private var step: Step = UserDefaults.standard.string(forKey: "welcome") == "signin" ? .signIn : .tour

    var body: some View {
        ZStack {
            switch step {
            case .tour:
                TourView { go(.background) }
            case .background:
                BackgroundStep { go(.welcome) }
            case .welcome:
                WelcomeStep { go(.signIn) }
            case .signIn:
                SignInView { go(.welcome) }
            }
        }
        .background {
            ZStack {
                OnboardingBackdrop()
                if step != .tour {
                    Wallpaper(background: app.background, photo: app.photo).transition(.opacity)
                }
            }
            .animation(Motion.gentle, value: app.background)
        }
    }

    private func go(_ next: Step) {
        withAnimation(.smooth(duration: 0.45)) { step = next }
    }
}

/// The Appearance presets on glass over the background they choose, which stays on this device until signing in saves it.
private struct BackgroundStep: View {
    let done: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let options = BackgroundOption.choices(dark: scheme == .dark).filter { $0.gradient == nil }
        VStack(spacing: Space.l) {
            Spacer(minLength: 0)
            VStack(spacing: Space.xs) {
                Text("Choose a background").font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text("You can change it later in Settings.").font(.body).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .onBackground()
            let row = options.count == 4 ? 2 : 3
            VStack(spacing: Space.m) {
                ForEach(Array(stride(from: 0, to: options.count, by: row)), id: \.self) { start in
                    HStack(spacing: Space.s) {
                        ForEach(options[start..<min(start + row, options.count)]) { option in
                            Button { app.pick(option) } label: {
                                Thumbnail(name: option.name, selected: option.matches(app.background)) { BackgroundPreview(background: option.background) }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(option.matches(app.background) ? .isSelected : [])
                        }
                    }
                }
            }
            .padding(Space.l)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.large))
            Spacer(minLength: 0)
            Button { Haptics.tap(); done() } label: { Text("Continue").onboardingButton() }
                .buttonStyle(.plain)
                .frame(maxWidth: 400)
                .accessibilityIdentifier("backgroundContinue")
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// What Hearth is, then the two ways in.
private struct WelcomeStep: View {
    let signIn: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: Space.xxl)
            VStack(spacing: Space.m) {
                HearthMark()
                    .stroke(.primary, style: StrokeStyle(lineWidth: 5.5, lineJoin: .round))
                    .frame(width: 50, height: 52)
                    .accessibilityHidden(true)
                VStack(spacing: Space.xs) {
                    Text("Hearth").font(.system(.largeTitle, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text("Your home, calm and at hand").font(.title3).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
            }
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            Spacer(minLength: Space.xxl)
            Spacer(minLength: Space.xxl)
            VStack(spacing: Space.l) {
                VStack(spacing: Space.xs) {
                    Button(action: signIn) { Text("Sign in").onboardingButton() }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("welcomeSignIn")
                        .accessibilityHint("Use your Hearth account to connect your home")
                    caption("Use your Hearth account to connect your home")
                }
                VStack(spacing: Space.xs) {
                    Button { app.startDemo() } label: {
                        Text("Try the demo home").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 52)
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
        .padding(.bottom, Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onBackground()
        .onAppear { withAnimation(.smooth(duration: 0.7)) { shown = true } }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).accessibilityHidden(true)
    }
}
