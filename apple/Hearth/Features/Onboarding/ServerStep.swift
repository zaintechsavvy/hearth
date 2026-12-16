import SwiftUI

/// The Hearth to connect to, starting from the last one that answered, checked by reaching it before signing in.
struct ServerStep: View {
    let back: () -> Void
    let next: (URL) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var address = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var url: URL? { APIClient.normalize(address) }

    var body: some View {
        OnboardingPage(
            symbol: .system("server.rack"),
            title: "Your Hearth",
            subtitle: "The server that runs your home.",
            back: back,
            primary: OnboardingAction(title: busy ? "Connecting" : "Continue", id: "serverContinue", enabled: url != nil && !busy, action: check),
            secondary: OnboardingAction(title: "What's my Hearth address?", id: "serverHelp") { openURL(Self.help) }
        ) {
            VStack(spacing: Space.xs) {
                OnboardingGroup {
                    OnboardingField(title: "Hearth address", text: $address, content: .URL, keyboard: .URL)
                        .focused($focused)
                        .submitLabel(.continue)
                        .onSubmit(check)
                        .onChange(of: address) { error = nil }
                }
                if let error {
                    OnboardingNote(error, error: true)
                } else if let url, Self.local(url) {
                    OnboardingNote("Hearth will ask to find devices on your local network to reach this address.")
                }
            }
            .animation(Motion.fade, value: error)
            .animation(Motion.fade, value: url.map(Self.local))
        }
        .onAppear { if address.isEmpty { address = app.server } }
    }

    /// The Install guide's section on which address to enter for each way of running Hearth.
    private static let help = URL(string: "https://hearth-kappa-six.vercel.app/install#address")!

    private func check() {
        guard let url, !busy else { return }
        busy = true
        error = nil
        Task {
            do throws(ServerProblem) {
                try await APIClient.check(url)
                app.remember(server: url)
                focused = false
                Haptics.tap()
                next(url)
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }

    /// An address only the local network reaches, which iOS asks about the first time Hearth connects to it.
    private static func local(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        let privateIP = parts.count == 4 && (parts[0] == 10 || parts[0] == 192 && parts[1] == 168 || parts[0] == 172 && (16...31).contains(parts[1]))
        return host.hasSuffix(".local") || host == "localhost" || privateIP
    }
}
