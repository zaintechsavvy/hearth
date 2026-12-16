import SwiftUI

/// Signed out: the welcome with its two ways in, then the Hearth to connect to, then signing in or creating an account.
/// The demo home needs neither and is the tour. `-welcome signin` opens on signing in to the saved Hearth, and
/// `-welcome server` on choosing one.
struct OnboardingView: View {
    enum Step { case welcome, server, account }

    @Environment(AppModel.self) private var app
    @State private var step = Self.launchStep
    @State private var server: URL?

    var body: some View {
        ZStack {
            switch step {
            case .welcome:
                WelcomeStep { go(.server) }.transition(.opacity)
            case .server:
                ServerStep(back: { go(.welcome) }) { url in
                    server = url
                    go(.account)
                }
                .transition(.opacity)
            case .account:
                SignInView(server: server ?? APIClient.normalize(app.server) ?? URL(string: AppModel.defaultServer)!) { go(.server) }
                    .transition(.opacity)
            }
        }
        .environment(\.veiled, true)
        .background { OnboardingBackdrop() }
    }

    private static var launchStep: Step {
        switch UserDefaults.standard.string(forKey: "welcome") {
        case "signin"?: .account
        case "server"?: .server
        default: .welcome
        }
    }

    private func go(_ next: Step) {
        withAnimation(Motion.reduced(.smooth(duration: 0.4))) { step = next }
    }
}

/// The mark, one line on what Hearth is, and the two ways in.
private struct WelcomeStep: View {
    let connect: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var shown = false

    private var regular: Bool { sizeClass == .regular }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: Space.xxl)
            VStack(spacing: regular ? Space.l : Space.m) {
                HearthMark()
                    .stroke(.primary, style: StrokeStyle(lineWidth: regular ? 7 : 5, lineJoin: .round))
                    .frame(width: regular ? 64 : 46, height: regular ? 67 : 48)
                    .accessibilityHidden(true)
                VStack(spacing: Space.xs) {
                    Text("Hearth").font(regular ? .largeTitle.weight(.medium) : .title.weight(.medium)).accessibilityAddTraits(.isHeader)
                    Text("Your home, calm and at hand.").font(regular ? .title3 : .body).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
            }
            .opacity(shown ? 1 : 0)
            Spacer(minLength: Space.xxl)
            Spacer(minLength: Space.xxl)
            VStack(spacing: Space.s) {
                Button { Haptics.tap(); connect() } label: { Text("Connect to your Hearth").onboardingButton() }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("welcomeSignIn")
                    .accessibilityHint("Sign in, or create an account, on your Hearth server")
                Button { Haptics.tap(); app.startDemo() } label: {
                    Text("Try the demo").font(regular ? .title3.weight(.medium) : .body.weight(.medium)).frame(maxWidth: .infinity, minHeight: regular ? 60 : 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("tryDemo")
                .accessibilityHint("A sample home on this device, no account needed")
            }
            .frame(maxWidth: 400)
            .opacity(shown ? 1 : 0)
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, regular ? Space.xl : Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onBackground()
        .onAppear { withAnimation(Motion.reduced(.smooth(duration: 0.7))) { shown = true } }
    }
}
