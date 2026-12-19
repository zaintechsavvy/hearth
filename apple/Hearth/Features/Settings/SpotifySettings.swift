import AuthenticationServices
import SwiftUI

/// Spotify in the music player: a Spotify app with the app's redirect URI, its Client ID, then a sign-in in a browser
/// sheet that Spotify sends straight back to the app, so a Hearth on plain http at home can connect. The server trades
/// the code for tokens.
struct SpotifySettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @Environment(\.webAuthenticationSession) private var browser
    @State private var clientId = ""
    @State private var busy = false
    @State private var outcome: (ok: Bool, text: String)?
    @State private var copied = false
    @State private var showsApp = false

    /// The scheme of the server's `APP_REDIRECT_URI`, which Spotify sends the browser sheet back to.
    private static let scheme = "hearth-spotify"
    private static let denied = "Spotify was not allowed to share your library. Connect again and choose Agree."

    private var valid: Bool { clientId.count == 32 && clientId.allSatisfy { $0.isLetter || $0.isNumber } }

    var body: some View {
        GlassForm {
            if let outcome {
                Section {
                    Label { TwoLine(title: outcome.ok ? "Spotify Connected" : "Spotify Did Not Connect", detail: outcome.text) } icon: {
                        Image(systemName: outcome.ok ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(outcome.ok ? .green : .primary)
                    }
                }
            }
            if model.demo && Self.preview == nil {
                Section {
                    Label("Not available in the demo home", systemImage: "music.note")
                } footer: {
                    GlassFooter(SettingsModel.demoNote)
                }
            } else if let spotify = Self.preview.map({ Self.previewed($0, model.settings?.spotify) }) ?? model.settings?.spotify {
                if spotify.linked {
                    Section {
                        LabeledContent { Text(spotify.account ?? "Spotify") } label: { Label("Account", systemImage: "person.crop.circle") }
                    } footer: {
                        GlassFooter("Playing needs Spotify Premium.")
                    }
                    Section {
                        DestructiveButton(title: "Disconnect", question: "Disconnect Spotify?", message: "Its library leaves the music player.", confirm: "Disconnect") {
                            await model.send("spotify", "DELETE")
                            outcome = nil
                        }
                    }
                    if !spotify.fromEnv {
                        Section { MoreRow(title: "Spotify App", symbol: "app.badge", isOpen: $showsApp) }
                        if showsApp { steps(spotify) }
                    }
                } else {
                    if !spotify.fromEnv { steps(spotify) }
                    Section {
                        connectButton(spotify)
                    } footer: {
                        GlassFooter("Playing needs Spotify Premium.")
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            ErrorSection()
        }
        .listSectionSpacing(Space.l)
        .contentMargins(.top, Space.xxs, for: .scrollContent)
        .calmChange(model.settings)
        .calmChange(outcome?.text)
        .calmChange(valid || clientId.isEmpty)
        .onAppear { clientId = Self.preview == "entered" ? "0123456789abcdef0123456789abcdef" : model.settings?.spotify.clientId ?? "" }
    }

    @ViewBuilder private func steps(_ spotify: HomeSettings.Spotify) -> some View {
        Section {
            SpotifyStep(number: 1, title: "Open Spotify Developer", detail: "Create an app and tick Web API.") {
                if let dashboard = URL(string: "https://developer.spotify.com/dashboard") {
                    Link(destination: dashboard) { Text("Open") }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .accessibilityLabel("Open Spotify Developer")
                }
            }
            SpotifyStep(number: 2, title: "Add this Redirect URI") {
                EmptyView()
            } below: {
                HStack(spacing: Space.xs) {
                    Text(spotify.redirectUri)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, Space.xs)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Space.s)
                        .frame(minHeight: 44)
                        .background(SettingsInk.well, in: .rect(cornerRadius: 12, style: .continuous))
                    Button {
                        UIPasteboard.general.string = spotify.redirectUri
                        copied = true
                        Haptics.success()
                    } label: {
                        Text(copied ? "Copied" : "Copy").contentTransition(.opacity)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .accessibilityLabel(copied ? "Copied" : "Copy redirect URI")
                }
            }
            SpotifyStep(number: 3, title: "Paste your Client ID") {
                EmptyView()
            } below: {
                HStack(spacing: Space.xs) {
                    TextField("Client ID", text: $clientId, prompt: Text("Client ID"))
                        .font(.footnote.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { if valid { connect(spotify) } }
                        .padding(.horizontal, Space.s)
                        .frame(minHeight: 44)
                        .background(SettingsInk.well, in: .rect(cornerRadius: 12, style: .continuous))
                        .accessibilityIdentifier("spotifyClientId")
                    PasteButton(payloadType: String.self) { pasted in
                        if let text = pasted.first?.trimmingCharacters(in: .whitespacesAndNewlines) { clientId = text; Haptics.tick() }
                    }
                    .labelStyle(.titleOnly)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
            }
        } footer: {
            if !clientId.isEmpty && !valid { GlassFooter("A Client ID is 32 letters and numbers.", warning: true) } else if spotify.linked { GlassFooter("Changing it signs Spotify out.") }
        }
        if spotify.linked { Section { connectButton(spotify) } }
    }

    private func connectButton(_ spotify: HomeSettings.Spotify) -> some View {
        Button { connect(spotify) } label: {
            Text(busy ? "Connecting…" : spotify.linked ? "Reconnect Spotify" : "Connect Spotify").frame(maxWidth: .infinity)
        }
        .buttonStyle(.settings(.primary))
        .disabled(busy || (spotify.fromEnv ? false : !valid))
        .accessibilityIdentifier("connectSpotify")
    }

    private func connect(_ spotify: HomeSettings.Spotify) {
        guard let client = app.client else { return }
        busy = true
        outcome = nil
        let typed = clientId.trimmingCharacters(in: .whitespaces)
        Haptics.tap()
        Task {
            defer { busy = false }
            if !spotify.fromEnv, typed != spotify.clientId, await model.send("spotify", "PUT", ["clientId": .string(typed)]) == nil { return }
            do {
                let start = try await client.change("spotify", "POST")
                guard let url = start.url.flatMap(URL.init(string:)), let ticket = start.ticket else {
                    outcome = (false, "Update Hearth on your server to connect Spotify from the app.")
                    return
                }
                let back = try await browser.authenticate(using: url, callback: .customScheme(Self.scheme), preferredBrowserSession: .ephemeral, additionalHeaderFields: [:])
                let answer = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let value = { (name: String) in answer.first { $0.name == name }?.value }
                guard let code = value("code") else {
                    outcome = (false, value("error") == "access_denied" ? Self.denied : "The sign-in did not finish. Try again.")
                    return
                }
                _ = try await client.change("spotify/callback", "POST", ["code": .string(code), "state": .string(value("state") ?? ""), "ticket": .string(ticket)])
                outcome = (true, "Find your playlists in the music player's library.")
                await model.load()
                await model.store.refresh()
            } catch ASWebAuthenticationSessionError.canceledLogin {
            } catch {
                outcome = (false, error.localizedDescription)
            }
        }
    }
}

/// One numbered step of setting up Spotify: what to do, a control beside it, and anything it needs under it.
private struct SpotifyStep<Trailing: View, Below: View>: View {
    let number: Int
    let title: String
    var detail: String?
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var below: Below
    @ScaledMetric(relativeTo: .body) private var size = 28.0

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                Text("\(number)")
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .frame(width: size, height: size)
                    .glassEffect(.regular, in: .circle)
                    .accessibilityHidden(true)
                TwoLine(title: title, detail: detail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                trailing
            }
            below.padding(.leading, size + Space.s)
        }
        .padding(.vertical, Space.xxs)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Step \(number), \(title)")
    }
}

extension SpotifyStep where Below == EmptyView {
    init(number: Int, title: String, detail: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.init(number: number, title: title, detail: detail, trailing: trailing) { EmptyView() }
    }
}

extension SpotifySettings {
    /// `-spotify-preview setup|entered|connected|env` shows a state in the demo home, for screenshots. Debug builds only.
    static var preview: String? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "spotify-preview")
        #else
        nil
        #endif
    }

    static func previewed(_ state: String, _ base: HomeSettings.Spotify?) -> HomeSettings.Spotify {
        var spotify = base ?? HomeSettings.Spotify(clientId: "", fromEnv: false, account: nil, linked: false, redirectUri: "hearth-spotify://callback")
        spotify.fromEnv = state == "env"
        spotify.linked = state == "connected"
        spotify.account = spotify.linked ? "Alex Rivera" : nil
        return spotify
    }
}
