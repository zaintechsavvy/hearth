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
    @State private var appMade = false
    @State private var changing = false
    @State private var copied = false

    private static let outcomes = [
        "connected": "Spotify is connected. Open the music player's library to find your playlists and recent plays.",
        "denied": "Spotify was not allowed to share your library. Connect again and choose Agree.",
        "expired": "That sign in ran out. Connect again from here.",
        "client": "Paste your Spotify app's Client ID first, then connect.",
    ]

    private var valid: Bool { clientId.count == 32 && clientId.allSatisfy { $0.isLetter || $0.isNumber } }

    var body: some View {
        SettingsPage(title: "Spotify", description: "Your playlists and albums in the music player, played on your speakers. Playing needs Spotify Premium.") {
            if let outcome { SettingsNotice(title: outcome.ok ? "Spotify is connected" : "Spotify did not connect", text: outcome.text, ok: outcome.ok) }
            if let spotify = model.settings?.spotify {
                SettingsPanel {
                    if spotify.linked {
                        PanelRow(icon: "music.note", title: spotify.account ?? "Spotify", meta: "The music library uses this account.") {
                            SettingsBadge(text: "Connected", tone: .success)
                            ConfirmButton(label: "Disconnect", prompt: "Disconnect Spotify?") { await model.send("spotify", "DELETE"); outcome = nil }
                        }
                        MoreOptions(label: "Spotify app setup") { steps(spotify) }
                    } else {
                        steps(spotify)
                    }
                }
            } else {
                SettingsPanel { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
            }
            SettingsError()
        }
        .onAppear {
            clientId = model.settings?.spotify.clientId ?? ""
            appMade = !clientId.isEmpty || model.settings?.spotify.fromEnv == true
        }
    }

    private func steps(_ spotify: HomeSettings.Spotify) -> some View {
        let saved = !spotify.clientId.isEmpty || spotify.fromEnv
        let editing = !saved || changing
        return VStack(alignment: .leading, spacing: 20) {
            SetupStep(number: 1, title: "Create a Spotify app", state: appMade ? .done : .current, last: false) {
                Text("Open developer.spotify.com/dashboard, choose Create app, tick Web API, and add this Redirect URI exactly.").stepText()
                HStack(spacing: 12) {
                    Text(spotify.redirectUri).font(.caption.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    Button(copied ? "Copied" : "Copy", systemImage: "doc.on.doc") { copy(spotify) }.buttonStyle(.settings(small: true))
                }
                .padding(.leading, 12)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SettingsInk.well))
                Button("I added it") { withAnimation(.smooth) { appMade = true } }.buttonStyle(.settings())
            } summary: {
                HStack(spacing: 12) {
                    Text(spotify.redirectUri).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                    Button(copied ? "Copied" : "Copy") { copy(spotify) }.buttonStyle(.plain).underline()
                }
            }
            SetupStep(number: 2, title: "Paste its Client ID", state: !appMade ? .next : editing ? .current : .done, last: false) {
                Text("Save the app, then copy the Client ID from its Settings page. Hearth signs in with PKCE, so it needs no client secret.").stepText()
                SettingsField(label: "Client ID", help: spotify.linked ? "Changing it signs Spotify out." : nil, problem: !clientId.isEmpty && !valid ? "A Client ID is 32 letters and numbers." : nil) {
                    TextField(spotify.fromEnv ? "Set by SPOTIFY_CLIENT_ID" : "32 letters and numbers", text: $clientId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                }
            } summary: {
                HStack(spacing: 12) {
                    Text(spotify.clientId.isEmpty ? "Set by SPOTIFY_CLIENT_ID" : spotify.clientId).font(spotify.clientId.isEmpty ? .subheadline : .caption.monospaced()).lineLimit(1)
                    Button("Change Client ID") { withAnimation(.smooth) { changing = true } }.buttonStyle(.plain).underline()
                }
            }
            SetupStep(number: 3, title: "Connect Spotify", state: appMade && (!editing || valid) ? .current : .next, last: true) {
                Text(model.demo ? "The demo home has no Spotify. Sign in to your own Hearth to connect it." : "Spotify asks you to agree, then sends you back here.").stepText()
                HStack(spacing: 12) {
                    Button(busy ? "Connecting" : editing && clientId != spotify.clientId ? "Save and connect Spotify" : spotify.linked ? "Reconnect Spotify" : "Connect Spotify") { connect(spotify) }
                        .buttonStyle(.settings(.primary))
                        .disabled(busy || model.demo || (clientId.isEmpty ? !spotify.fromEnv : !valid))
                    if changing {
                        Button("Cancel") { withAnimation(.smooth) { changing = false; clientId = spotify.clientId } }.buttonStyle(.plain).underline().font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            } summary: { EmptyView() }
        }
        .padding(20)
    }

    private func copy(_ spotify: HomeSettings.Spotify) {
        UIPasteboard.general.string = spotify.redirectUri
        copied = true
        withAnimation(.smooth) { appMade = true }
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

/// One numbered setup step: a done step shows a summary, the current one its controls, and a later one only its name.
private struct SetupStep<Content: View, Summary: View>: View {
    enum State { case done, current, next }
    let number: Int
    let title: String
    let state: State
    let last: Bool
    @ViewBuilder var content: Content
    @ViewBuilder var summary: Summary
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                Circle().fill(state == .current ? Color.primary : state == .done ? Color.green.opacity(0.16) : .clear)
                if state == .next { Circle().strokeBorder(SettingsInk.hairline) }
                if state == .done {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.green)
                } else {
                    Text("\(number)").font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(state == .current ? (scheme == .dark ? Color.black : .white) : SettingsInk.muted)
                }
            }
            .frame(width: 28, height: 28)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(alignment: .top) { if !last { SettingsInk.hairline.frame(width: 1).padding(.top, 34).padding(.bottom, -14) } }
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.callout.weight(state == .next ? .regular : .medium)).foregroundStyle(state == .next ? SettingsInk.muted : .primary)
                switch state {
                case .done: summary.font(.subheadline).foregroundStyle(.secondary)
                case .current: content
                case .next: EmptyView()
                }
            }
            .padding(.top, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private extension Text {
    func stepText() -> some View { font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}
