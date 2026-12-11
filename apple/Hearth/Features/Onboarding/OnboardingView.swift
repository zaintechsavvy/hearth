import SwiftUI

/// Signed out: a short tour of how Hearth works, the welcome with its two ways in, then signing in or creating an
/// account. The demo home needs neither. `-welcome signin` opens on signing in.
struct OnboardingView: View {
    enum Step { case tour, welcome, signIn }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = UserDefaults.standard.string(forKey: "welcome") == "signin" ? .signIn : .tour

    var body: some View {
        ZStack {
            switch step {
            case .tour:
                TourView { go(.welcome) }
                    .transition(move(edge: .leading))
            case .welcome:
                WelcomeStep { go(.signIn) }
                    .transition(move(edge: .leading))
            case .signIn:
                SignInView { go(.welcome) }
                    .transition(move(edge: .trailing))
            }
        }
        .background { OnboardingBackdrop() }
    }

    private func move(edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: edge == .leading ? -32 : 32)), removal: .opacity.combined(with: .offset(x: edge == .leading ? -32 : 32)))
    }

    private func go(_ next: Step) {
        withAnimation(.smooth(duration: 0.45)) { step = next }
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
        .onAppear { withAnimation(.smooth(duration: 0.7)) { shown = true } }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).accessibilityHidden(true)
    }
}
