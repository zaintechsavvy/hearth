import AuthenticationServices
import SwiftUI

/// Spotify in the music player, connected the web's way: a Spotify app with Hearth's Redirect URI, its Client ID, then a
/// sign in in a browser sheet that comes back to the app.
struct SpotifySettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @Environment(\.webAuthenticationSession) private var browser
    @State private var clientId = ""
    @State private var busy = false
    @State private var outcome: (ok: Bool, text: String)?
    @State private var disconnecting = false

    private static let outcomes = [
        "connected": "Spotify is connected. Open the music player's library to find your playlists and recent plays.",
        "denied": "Spotify was not allowed to share your library. Connect again and choose Agree.",
        "expired": "That sign in ran out. Connect again from here.",
        "client": "Paste your Spotify app's Client ID first, then connect.",
    ]

    private var valid: Bool { clientId.count == 32 && clientId.allSatisfy { $0.isLetter || $0.isNumber } }

    var body: some View {
        Form {
            if let spotify = model.settings?.spotify {
                if let outcome {
                    Section { Label(outcome.text, systemImage: outcome.ok ? "checkmark.circle" : "exclamationmark.triangle").foregroundStyle(outcome.ok ? .green : .red) }
                }
                if spotify.linked {
                    Section {
                        SettingRow(title: spotify.account ?? "Spotify", detail: "The music library uses this account.") {
                            Text("Connected").font(.caption.weight(.medium)).foregroundStyle(.green)
                        }
                        Button("Disconnect", role: .destructive) { disconnecting = true }
                    }
                }
                Section {
                    Text("Open developer.spotify.com/dashboard, choose Create app, tick Web API, and add this Redirect URI exactly.")
                    HStack {
                        Text(spotify.redirectUri).font(.footnote.monospaced()).textSelection(.enabled)
                        Spacer()
                        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = spotify.redirectUri }.labelStyle(.iconOnly)
                    }
                } header: {
                    Text("1. Create a Spotify app")
                }
                Section {
                    TextField(spotify.fromEnv ? "Set by SPOTIFY_CLIENT_ID" : "32 letters and numbers", text: $clientId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                } header: {
                    Text("2. Paste its Client ID")
                } footer: {
                    Text(!clientId.isEmpty && !valid ? "A Client ID is 32 letters and numbers." : spotify.linked ? "Changing it signs Spotify out. Hearth signs in with PKCE, so it needs no client secret." : "Hearth signs in with PKCE, so it needs no client secret.")
                }
                Section {
                    Button(busy ? "Connecting" : clientId != spotify.clientId ? "Save and connect Spotify" : spotify.linked ? "Reconnect Spotify" : "Connect Spotify") { connect(spotify) }
                        .disabled(busy || model.demo || (clientId.isEmpty ? !spotify.fromEnv : !valid))
                } header: {
                    Text("3. Connect Spotify")
                } footer: {
                    Text(model.demo ? "The demo home has no Spotify. Sign in to your own Hearth to connect it." : "Spotify asks you to agree, then sends you back here. Playing needs Spotify Premium.")
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            SettingsError()
        }
        .navigationTitle("Spotify")
        .onAppear { clientId = model.settings?.spotify.clientId ?? "" }
        .confirmationDialog("Disconnect Spotify?", isPresented: $disconnecting, titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) { Task { await model.send("spotify", "DELETE"); outcome = nil } }
        }
    }

    private func connect(_ spotify: HomeSettings.Spotify) {
        guard let client = app.client else { return }
        busy = true
        outcome = nil
        let typed = clientId.trimmingCharacters(in: .whitespaces)
        Task {
            defer { busy = false }
            if typed != spotify.clientId, await model.send("spotify", "PUT", ["clientId": .string(typed)]) == nil { return }
            do {
                guard let url = try await client.change("spotify", "POST").url.flatMap(URL.init(string:)) else { return }
                let back = try await browser.authenticate(using: url, callback: .customScheme("hearth"), preferredBrowserSession: .ephemeral, additionalHeaderFields: [:])
                let result = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems
                let code = result?.first { $0.name == "spotify" }?.value ?? "failed"
                outcome = (code == "connected", Self.outcomes[code] ?? result?.first { $0.name == "reason" }?.value ?? "Spotify did not finish signing in. Try again.")
                await model.load()
                await model.store.refresh()
            } catch ASWebAuthenticationSessionError.canceledLogin {
            } catch {
                outcome = (false, error.localizedDescription)
            }
        }
    }
}
