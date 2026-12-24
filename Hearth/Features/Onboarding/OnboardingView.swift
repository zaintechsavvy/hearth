import SwiftUI

/// Signed out: the welcome with its two ways in, then the Hearth to connect to, then signing in or creating an account.
/// The demo home needs neither and is the tour. `-welcome signin` opens on signing in to the saved Hearth, and
/// `-welcome server` on choosing one. Signed in to a Hearth that stopped answering as one, it opens on choosing another.
struct OnboardingView: View {
    enum Step: Int { case welcome, server, account }

    var lost = false
    @Environment(AppModel.self) private var app
    @State private var step: Step
    @State private var forward = true
    @State private var server: URL?

    init(lost: Bool = false) {
        self.lost = lost
        _step = State(initialValue: lost ? .server : Self.launchStep)
    }

    var body: some View {
        ZStack {
            Group {
                switch step {
                case .welcome:
                    WelcomeStep { go(.server) }
                case .server:
                    ServerStep(back: lost ? nil : { go(.welcome) }, lost: lost) { url in
                        server = url
                        go(.account)
                    }
                case .account:
                    if let url = server ?? APIClient.normalize(app.server) { SignInView(server: url) { go(.server) } }
                }
            }
            .transition(.onboarding(forward: forward))
        }
        .environment(\.veiled, true)
        .onChange(of: app.offeredServer, initial: true) { if app.offeredServer != nil, step != .server { go(.server) } }
        .background { OnboardingBackdrop() }
    }

    private static var launchStep: Step {
        switch UserDefaults.standard.string(forKey: "welcome") {
        case "signin"? where UserDefaults.standard.string(forKey: "server") != nil: .account
        case "server"?, "signin"?: .server
        default: .welcome
        }
    }

    private func go(_ next: Step) {
        forward = next.rawValue > step.rawValue
        withAnimation(.onboardingStep) { step = next }
    }
}

/// The mark, one line on what Hearth is, and the two ways in.
private struct WelcomeStep: View {
    let connect: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        OnboardingPage(
            symbol: .mark,
            title: "Hearth",
            subtitle: "Your home, calm and at hand.",
            primary: OnboardingAction(title: "Connect to your Hearth", id: "welcomeSignIn", hint: "Sign in, or create an account, on your Hearth server") {
                Haptics.tap()
                connect()
            },
            secondary: OnboardingAction(title: "Try the demo", id: "tryDemo", hint: "A sample home on this device, no account needed") { app.startDemo() }
        ) {}
    }
}
