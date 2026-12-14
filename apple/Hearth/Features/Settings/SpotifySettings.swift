import AuthenticationServices
import SwiftUI

/// Spotify in the music player: a Spotify app with Hearth's redirect URI, its Client ID, then a sign-in in a browser
/// sheet that comes back to the app.
struct SpotifySettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @Environment(\.webAuthenticationSession) private var browser
    @State private var clientId = ""
    @State private var busy = false
    @State private var outcome: (ok: Bool, text: String)?
    @State private var copied = false
    @State private var showsApp = false

    private static let outcomes = [
        "connected": "Find your playlists in the music player's library.",
        "denied": "Spotify was not allowed to share your library. Connect again and choose Agree.",
        "expired": "That sign-in ran out. Connect again.",
        "client": "Paste your Spotify app's Client ID first.",
    ]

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
            if model.demo {
                Section {
                    Label("Not available in the demo home", systemImage: "music.note")
                } footer: {
                    GlassFooter(SettingsModel.demoNote)
                }
            } else if let spotify = model.settings?.spotify {
                if spotify.linked {
                    Section {
                        LabeledContent { Text(spotify.account ?? "Spotify") } label: { Label("Account", systemImage: "person.crop.circle") }
                    } footer: {
                        GlassFooter("Playing needs Spotify Premium.")
                    }
                    Section {
                        DestructiveButton(title: "Disconnect Spotify", question: "Disconnect Spotify?", message: "Its library leaves the music player.", confirm: "Disconnect") {
                            await model.send("spotify", "DELETE")
                            outcome = nil
                        }
                    }
                    Section { MoreRow(title: "Spotify App", symbol: "app.badge", isOpen: $showsApp) }
                    if showsApp { setup(spotify) }
                } else {
                    setup(spotify)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            ErrorSection()
        }
        .calmChange(model.settings)
        .calmChange(outcome?.text)
        .calmChange(valid || clientId.isEmpty)
        .onAppear { clientId = model.settings?.spotify.clientId ?? "" }
    }

    @ViewBuilder private func setup(_ spotify: HomeSettings.Spotify) -> some View {
        Section {
            if let dashboard = URL(string: "https://developer.spotify.com/dashboard") {
                Link(destination: dashboard) { Label("Open Spotify Dashboard", systemImage: "arrow.up.right.square") }
            }
            HStack(spacing: 12) {
                TwoLine(title: "Redirect URI", detail: spotify.redirectUri).textSelection(.enabled)
                Spacer(minLength: 0)
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = spotify.redirectUri
                    copied = true
                    Haptics.success()
                }
                .labelStyle(.iconOnly)
                .font(.body.weight(.medium))
                .frame(minWidth: 44, minHeight: 44)
                .contentTransition(.symbolEffect(.replace))
                .buttonStyle(.borderless)
                .accessibilityLabel(copied ? "Copied" : "Copy redirect URI")
            }
        } header: {
            GlassHeader("1. Create an App")
        } footer: {
            GlassFooter("Choose Create app, tick Web API, and add this redirect URI.")
        }
        Section {
            TextField("Client ID", text: $clientId, prompt: Text(spotify.fromEnv ? "Set by SPOTIFY_CLIENT_ID" : "32 letters and numbers"))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        } header: {
            GlassHeader("2. Paste Its Client ID")
        } footer: {
            if !clientId.isEmpty && !valid { GlassFooter("A Client ID is 32 letters and numbers.", warning: true) } else if spotify.linked { GlassFooter("Changing it signs Spotify out.") }
        }
        Section {
            Button(busy ? "Connecting…" : spotify.linked ? "Reconnect Spotify" : "Connect Spotify") { connect(spotify) }
                .disabled(busy || (clientId.isEmpty ? !spotify.fromEnv : !valid))
        } header: {
            GlassHeader("3. Connect")
        } footer: {
            GlassFooter("Playing needs Spotify Premium.")
        }
    }

    private func connect(_ spotify: HomeSettings.Spotify) {
        guard let client = app.client else { return }
        busy = true
        outcome = nil
        let typed = clientId.trimmingCharacters(in: .whitespaces)
        Haptics.tap()
        Task {
            defer { busy = false }
            if typed != spotify.clientId, await model.send("spotify", "PUT", ["clientId": .string(typed)]) == nil { return }
            do {
                guard let url = try await client.change("spotify", "POST").url.flatMap(URL.init(string:)) else { return }
                let back = try await browser.authenticate(using: url, callback: .customScheme("hearth"), preferredBrowserSession: .ephemeral, additionalHeaderFields: [:])
                let result = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems
                let code = result?.first { $0.name == "spotify" }?.value ?? "failed"
                outcome = (code == "connected", Self.outcomes[code] ?? result?.first { $0.name == "reason" }?.value ?? "The sign-in did not finish. Try again.")
                await model.load()
                await model.store.refresh()
            } catch ASWebAuthenticationSessionError.canceledLogin {
            } catch {
                outcome = (false, error.localizedDescription)
            }
        }
    }
}
