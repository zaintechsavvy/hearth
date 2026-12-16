import SwiftUI

/// The Hearth to connect to, starting from the last one that answered, checked by reaching it before signing in.
struct ServerStep: View {
    let back: () -> Void
    let next: (URL) -> Void
    @Environment(AppModel.self) private var app
    @State private var address = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var url: URL? { APIClient.normalize(address) }

    var body: some View {
        OnboardingPage(back: back) {
            OnboardingCard(title: "Your Hearth", detail: "The address of the Hearth server that runs your home.") {
                VStack(alignment: .leading, spacing: 6) {
                    OnboardingField(title: "Hearth address", text: $address, content: .URL, keyboard: .URL)
                        .focused($focused)
                        .submitLabel(.continue)
                        .onSubmit(check)
                        .onChange(of: address) { error = nil }
                    if let url, Self.local(url) {
                        Text("Hearth will ask to find devices on your local network to reach this address.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(.opacity)
                    }
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
                Button(action: check) {
                    Text(busy ? "Connecting" : "Continue").contentTransition(.opacity).onboardingButton()
                }
                .buttonStyle(.plain)
                .opacity(url == nil || busy ? 0.4 : 1)
                .disabled(url == nil || busy)
                .accessibilityIdentifier("serverContinue")
            }
            .animation(Motion.fade, value: error)
            .animation(Motion.fade, value: url.map(Self.local))
        }
        .onAppear { if address.isEmpty { address = app.server } }
    }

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
