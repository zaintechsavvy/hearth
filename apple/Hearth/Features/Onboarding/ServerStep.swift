import SwiftUI
import VisionKit

/// The Hearth to connect to, starting from the last one that answered, checked by reaching it before signing in. When the
/// saved one stopped answering as a Hearth, it says so, and a session the new address knows carries over without signing in.
struct ServerStep: View {
    let back: (() -> Void)?
    var lost = false
    let next: (URL) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var address = ""
    @State private var away = ""
    @State private var scanning = false
    @State private var busy = false
    @State private var error: String?
    @State private var finder = ServerFinder()
    @State private var lostHost: String?
    @FocusState private var focused: Bool

    private var url: URL? { APIClient.normalize(address) }
    private var awayURL: URL? { APIClient.normalize(away) }

    var body: some View {
        OnboardingPage(
            symbol: .system(lost ? "exclamationmark.triangle" : "server.rack"),
            title: lost ? "Can't reach your Hearth" : "Your Hearth",
            subtitle: lost ? "Nothing at \(lostHost ?? "") answers as a Hearth now. Choose where it runs." : "The server that runs your home.",
            back: back,
            primary: OnboardingAction(title: busy ? "Connecting" : "Continue", id: "serverContinue", enabled: url != nil && !busy, action: check),
            secondary: OnboardingAction(title: "What's my Hearth address?", id: "serverHelp") { openURL(Self.help) }
        ) {
            VStack(spacing: Space.xs) {
                if !finder.found.isEmpty {
                    OnboardingGroup {
                        ForEach(finder.found) { found in
                            Button {
                                address = found.url.absoluteString
                                check()
                            } label: {
                                OnboardingRow(symbol: "wifi", title: found.name, detail: "Found on your Wi-Fi", accessory: .chevron)
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                        }
                    }
                    .padding(.bottom, Space.s)
                }
                OnboardingGroup {
                    OnboardingField(title: "Hearth address", text: $address, content: .URL, keyboard: .URL)
                        .focused($focused)
                        .submitLabel(.continue)
                        .onSubmit(check)
                        .onChange(of: address) { error = nil }
                    OnboardingField(title: "Away address (optional)", text: $away, content: .URL, keyboard: .URL)
                        .submitLabel(.continue)
                        .onSubmit(check)
                        .onChange(of: away) { error = nil }
                }
                if let error {
                    OnboardingNote(error, error: true)
                } else if let url, Self.local(url) {
                    OnboardingNote("Hearth will ask to find devices on your local network to reach this address.")
                } else {
                    OnboardingNote("For when you're out: a Tailscale, Nabu Casa or your own domain address.")
                }
                if DataScannerViewController.isSupported {
                    OnboardingGroup {
                        Button { Haptics.tap(); scanning = true } label: {
                            OnboardingRow(symbol: "qrcode.viewfinder", title: "Scan QR code", detail: "From Hearth on the web", accessory: .chevron)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("serverScan")
                    }
                    .padding(.top, Space.s)
                }
            }
            .animation(Motion.fade, value: error)
            .animation(Motion.fade, value: finder.found)
            .animation(Motion.fade, value: url.map(Self.local))
        }
        .onChange(of: app.offeredServer, initial: true) {
            guard let offered = app.offeredServer else { return }
            app.offeredServer = nil
            address = offered.absoluteString
        }
        .onAppear {
            if lost, lostHost == nil { lostHost = URL(string: app.server)?.host() ?? app.server }
            if address.isEmpty, !lost { address = app.server }
            if away.isEmpty, !lost { away = app.away }
            finder.start()
        }
        .onDisappear { finder.stop() }
        .fullScreenCover(isPresented: $scanning) {
            CodeScanner { text in
                scanning = false
                guard let link = HearthLink(text) else { return }
                if case .join = link { app.open(link) }
                if let server = link.server {
                    address = server.absoluteString
                    check()
                }
            }
        }
    }

    /// The Install guide's section on which address to enter for each way of running Hearth.
    private static let help = URL(string: "https://hearth-kappa-six.vercel.app/install#address")!

    private func check() {
        guard let url, !busy else { return }
        busy = true
        error = nil
        Task {
            do throws(ServerProblem) {
                do throws(ServerProblem) {
                    try await APIClient.check(url)
                } catch {
                    guard let awayURL else { throw error }
                    try await APIClient.check(awayURL)
                }
                app.remember(server: url, away: awayURL)
                focused = false
                Haptics.tap()
                if lost, await app.moveSession() { return }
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
