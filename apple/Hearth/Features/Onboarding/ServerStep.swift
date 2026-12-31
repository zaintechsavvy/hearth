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
    @FocusState private var focused: Bool

    private var url: URL? { APIClient.normalize(address) }
    private var awayURL: URL? { APIClient.normalize(away) }

    var body: some View {
        OnboardingPage(
            symbol: .system(lost ? "exclamationmark.triangle" : "server.rack"),
            title: lost ? "Can't reach your Hearth" : "Your Hearth",
            subtitle: lost ? "Check your saved addresses or reconnect to your network." : "The server that runs your home.",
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
                HStack(alignment: .top, spacing: Space.s) {
                    ConnectionTest(label: "Home", address: address)
                    Spacer()
                    ConnectionTest(label: "Away", address: away)
                }
                if HearthProbe.usesTailscale(awayURL) { TailscaleHelp() }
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
            if address.isEmpty { address = app.server }
            if away.isEmpty, address == app.server { away = app.away }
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
        let awayURL = self.awayURL
        guard away.isEmpty || awayURL != nil else { error = "Check the Away address."; return }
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
                guard url == self.url, awayURL == self.awayURL else { busy = false; return }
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

/// Each test runs against the text on screen, even when the other route is working.
struct ConnectionTest: View {
    let label: String
    let address: String
    @State private var result: HearthProbe?
    @State private var running = false
    @State private var task: Task<Void, Never>?
    private var url: URL? { APIClient.normalize(address) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button {
                guard let url else { return }
                result = nil
                running = true
                task = Task {
                    let outcome = await HearthProbe.run(url)
                    guard !Task.isCancelled else { return }
                    result = outcome
                    running = false
                }
            } label: {
                HStack {
                    if running { ProgressView().controlSize(.small) }
                    Text(running ? "Testing " + label + "…" : "Test " + label)
                }
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("test" + label)
            .disabled(running || url == nil)
            if let result, let url {
                Label(result.message(for: url), systemImage: result == .ready ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(result == .ready ? Color.green : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if url == nil && !address.isEmpty {
                Text("Enter a valid HTTP or HTTPS server address.").font(.footnote)
            }
        }
        .onChange(of: address) { reset() }
        .onDisappear { reset() }
    }

    private func reset() {
        task?.cancel()
        running = false
        result = nil
    }
}

struct TailscaleHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("This address needs Tailscale. To connect automatically, open VPN On Demand in Tailscale. Set Cellular to Always and Wi-Fi to Except On, then select your home Wi-Fi.")
            Link("VPN On Demand setup", destination: URL(string: "https://tailscale.com/docs/features/client/ios-vpn-on-demand?tab=ios")!)
        }
        .font(.footnote)
        .fixedSize(horizontal: false, vertical: true)
    }
}
