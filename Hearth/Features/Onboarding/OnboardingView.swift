import SwiftUI

/// The first launch, signed out: the welcome over the Lake photo, then signing in or creating an account. The demo home
/// needs neither. `-welcome signin` opens on signing in.
struct OnboardingView: View {
    enum Step { case welcome, signIn }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = UserDefaults.standard.string(forKey: "welcome") == "signin" ? .signIn : .welcome

    var body: some View {
        ZStack {
            switch step {
            case .welcome:
                WelcomeStep { go(.signIn) }
                    .transition(move(edge: .leading))
            case .signIn:
                SignInView { go(.welcome) }
                    .transition(move(edge: .trailing))
            }
        }
        .background { Wallpaper(background: .lake, photo: nil).ignoresSafeArea() }
    }

    private func move(edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: edge == .leading ? -32 : 32)), removal: .opacity.combined(with: .offset(x: edge == .leading ? -32 : 32)))
    }

    private func go(_ next: Step) {
        withAnimation(.smooth(duration: 0.45)) { step = next }
    }
}

/// One idea: what Hearth is, then the two ways in. It sits on the photo's dark sky and water in light and dark alike.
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
                    .stroke(.white, style: StrokeStyle(lineWidth: 5.5, lineJoin: .round))
                    .frame(width: 50, height: 52)
                    .accessibilityHidden(true)
                VStack(spacing: Space.xs) {
                    Text("Hearth").font(.system(.largeTitle, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text("Your home, calm and at hand").font(.title3).foregroundStyle(.white.opacity(0.78))
                }
                .multilineTextAlignment(.center)
            }
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            Spacer(minLength: Space.xxl)
            Spacer(minLength: Space.xxl)
            VStack(spacing: Space.s) {
                Button(action: signIn) {
                    Text("Sign in").frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.glassProminent)
                .tint(.white)
                .foregroundStyle(.black)
                .accessibilityIdentifier("welcomeSignIn")
                Button { app.startDemo() } label: {
                    Text("Try the demo home").frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("tryDemo")
            }
            .font(.body.weight(.semibold))
            .buttonBorderShape(.capsule)
            .frame(maxWidth: 400)
            .opacity(shown ? 1 : 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .onAppear { withAnimation(.smooth(duration: 0.7)) { shown = true } }
    }
}
