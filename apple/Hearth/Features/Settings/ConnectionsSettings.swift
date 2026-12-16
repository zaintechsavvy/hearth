import AuthenticationServices
import SwiftUI

/// Where Hearth finds the devices and music: Home Assistant, a Matter server, Frigate, Jellyfin, or the demo home.
struct ConnectionsSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store
    @State private var adding = UserDefaults.standard.bool(forKey: "addConnection")

    var body: some View {
        GlassForm {
            Section {
                ForEach(model.settings?.integrations ?? []) { integration in
                    let status = store.snapshot?.integrations.first { $0.id == integration.id }
                    let health = ConnectionHealth.of(status, in: store)
                    let row = LabeledContent {
                        HStack(spacing: Space.xs) {
                            StatusDot(health: health)
                            Text(status.map(Self.status) ?? health.label).foregroundStyle(health == .down ? .primary : .secondary).contentTransition(.numericText())
                        }
                    } label: {
                        Label {
                            TwoLine(title: integration.name, detail: integration.address ?? (integration.kind == "demo" ? "Simulated devices" : Connection.label(integration.kind)))
                        } icon: {
                            Image(systemName: Connection.symbol(integration.kind))
                        }
                    }
                    if model.demo {
                        row
                    } else {
                        NavigationLink {
                            ItemPage(title: integration.name, facts: facts(integration, status), remove: "Remove Connection",
                                     message: "Its devices disappear from Hearth.") {
                                await model.send("integrations", "DELETE", ["id": .string(integration.id)]) { $0.integrations.removeAll { $0.id == integration.id } } != nil
                            }
                        } label: { row }
                    }
                }
                if !model.demo { AddRow(title: "Add Connection") { adding = true } }
            } footer: {
                if model.demo { GlassFooter(SettingsModel.demoNote) } else if model.settings?.integrations.isEmpty == true { GlassFooter("Connect Home Assistant, a Matter server, or Jellyfin.") }
            }
            Section {
                NavigationLink { SettingsDetail(section: .spotify) } label: {
                    LabeledContent {
                        Text(model.settings.map { $0.spotify.linked ? $0.spotify.account ?? "On" : "Off" } ?? "")
                    } label: {
                        Label("Spotify", systemImage: SettingsSection.spotify.symbol)
                    }
                }
                .accessibilityIdentifier("spotifyRow")
            }
            ErrorSection()
        }
        .calmChange(model.settings)
        .calmChange(store.snapshot?.integrations)
        .calmChange(store.live)
        .sheet(isPresented: Binding { adding && !model.demo } set: { adding = $0 }) { AddConnectionSheet().environment(model) }
    }

    private static func status(_ status: IntegrationStatus) -> String {
        !status.ok ? "Not Responding" : status.kind == "jellyfin" ? "Music Library" : status.deviceCount.map { "\($0) \($0 == 1 ? "device" : "devices")" } ?? "Connected"
    }

    private func facts(_ integration: HomeSettings.Integration, _ status: IntegrationStatus?) -> [(String, String)] {
        [("Type", Connection.label(integration.kind))] + (integration.address.map { [("Address", $0)] } ?? []) + (status.map { [("Status", Self.status($0))] } ?? [])
            + (status?.error.map { [("Problem", $0)] } ?? [])
    }
}

enum Connection {
    static func label(_ kind: String) -> String {
        ["home-assistant": "Home Assistant", "matter": "Matter server", "frigate": "Frigate", "demo": "Demo home", "jellyfin": "Jellyfin"][kind] ?? kind
    }

    static func symbol(_ kind: String) -> String {
        ["matter": "point.3.filled.connected.trianglepath.dotted", "frigate": "web.camera", "demo": "sparkles", "jellyfin": "music.note.house"][kind] ?? "house"
    }

    /// The server's checks, so a mistyped address or a short token is caught before Hearth tries to connect.
    static func problem(kind: String, url: String, token: String, username: String = "", password: String = "") -> String? {
        let scheme = URL(string: url)?.scheme?.lowercased(), host = URL(string: url)?.host
        switch kind {
        case "home-assistant":
            if !["http", "https"].contains(scheme ?? "") || host == nil { return "Enter a full address, like http://homeassistant.local:8123" }
            if token.count < 20 { return "Paste a long-lived access token from your Home Assistant profile." }
        case "matter":
            if !["ws", "wss"].contains(scheme ?? "") || host == nil { return "Enter a WebSocket address, like ws://homeassistant.local:5580/ws" }
        case "frigate":
            if !["http", "https"].contains(scheme ?? "") || host == nil { return "Enter Frigate's address, like http://frigate.local:5000" }
            if !password.isEmpty && username.isEmpty { return "Enter the username that goes with the password." }
        case "jellyfin":
            if !["http", "https"].contains(scheme ?? "") || host == nil { return "Enter a full address, like http://jellyfin.local:8096" }
            if token.isEmpty, username.isEmpty { return "Paste an API key, or enter your Jellyfin username and password." }
        default: break
        }
        return nil
    }
}

/// Adds a connection after the server checks it answers, as the web's Add a connection does.
struct AddConnectionSheet: View {
    var onAdded: () -> Void = {}
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var browser
    @State private var kind = "home-assistant"
    @State private var name = ""
    @State private var url = ""
    @State private var token = ""
    @State private var withPassword = false
    @State private var username = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    private static let kinds = ["home-assistant", "matter", "frigate", "jellyfin", "demo"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(Self.kinds, id: \.self) { Text(Connection.label($0)).tag($0) }
                    }
                    .onChange(of: kind) { error = nil }
                } footer: {
                    switch kind {
                    case "home-assistant": Text("Lights, switches, fans and climate, through its REST API.")
                    case "matter": Text("Matter devices directly. Connect this or Home Assistant, not both, or devices show twice.")
                    case "frigate": Text("Cameras and what they detected, from a Frigate NVR.")
                    case "jellyfin": Text("Your music library in the music player, played on your speakers.")
                    default: Text("Simulated devices, to look around without hardware.")
                    }
                }
                if kind == "home-assistant" {
                    Section {
                        Button { signInWithHomeAssistant() } label: {
                            Text("Sign in with Home Assistant").fontWeight(.semibold).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(busy)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    } footer: {
                        Text("Or connect with an address and a long-lived token below.")
                    }
                }
                Section {
                    TextField("Name", text: $name, prompt: Text(Connection.label(kind)))
                    if kind == "home-assistant" {
                        TextField("Address", text: $url, prompt: Text("http://homeassistant.local:8123")).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("Access Token", text: $token).textInputAutocapitalization(.never)
                    } else if kind == "matter" {
                        TextField("Address", text: $url, prompt: Text("ws://homeassistant.local:5580/ws")).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    } else if kind == "frigate" {
                        TextField("Address", text: $url, prompt: Text("http://frigate.local:5000")).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("Username", text: $username, prompt: Text("Optional")).textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("Password", text: $password, prompt: Text("Optional"))
                        SecureField("Token", text: $token, prompt: Text("Optional")).textInputAutocapitalization(.never)
                    } else if kind == "jellyfin" {
                        TextField("Address", text: $url, prompt: Text("http://jellyfin.local:8096")).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Picker("Sign In With", selection: $withPassword) {
                            Text("API Key").tag(false)
                            Text("Password").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if withPassword {
                            TextField("Username", text: $username).textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                            SecureField("Password", text: $password).textContentType(.password)
                        } else {
                            SecureField("API Key", text: $token).textInputAutocapitalization(.never)
                        }
                    }
                } footer: {
                    if kind == "home-assistant" { Text("Make a long-lived token in Home Assistant under your profile, then Security.") }
                    if kind == "frigate" { Text("Port 5000 needs no sign in. On the authenticated port, usually 8971, add a username and password, or a token instead.") }
                    if kind == "jellyfin" { Text(withPassword ? "Hearth keeps only the sign in Jellyfin gives back, never the password." : "In Jellyfin, open the Dashboard, then API Keys, then add one for Hearth.") }
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.circle") }
                }
            }
            .calmChange(kind)
            .calmChange(error)
            .navigationTitle("Add Connection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else { Button(kind == "demo" ? "Add" : "Connect") { connect() } }
                }
            }
        }
    }

    private func signInWithHomeAssistant() {
        guard let client = app.client else { return }
        busy = true
        error = nil
        Haptics.tap()
        Task {
            defer { busy = false }
            do {
                let start = client.homeAssistantSignIn(address: url.trimmingCharacters(in: .whitespaces))
                let back = try await browser.authenticate(using: start, callback: .customScheme("hearth"), preferredBrowserSession: .ephemeral, additionalHeaderFields: client.token.map { ["Authorization": "Bearer \($0)"] } ?? [:])
                if let problem = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "error" })?.value {
                    error = problem
                    Haptics.error()
                    return
                }
                await model.load()
                await model.store.refresh()
                Haptics.success()
                onAdded()
                dismiss()
            } catch ASWebAuthenticationSessionError.canceledLogin {
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func connect() {
        let url = url.trimmingCharacters(in: .whitespaces), token = token.trimmingCharacters(in: .whitespaces)
        let jellyfinKey = kind == "jellyfin" && !withPassword ? token : "", signsIn = kind == "frigate" || kind == "jellyfin" && withPassword
        let username = signsIn ? username.trimmingCharacters(in: .whitespaces) : "", password = signsIn ? password : ""
        if let problem = Connection.problem(kind: kind, url: url, token: kind == "jellyfin" ? jellyfinKey : token, username: username, password: password) { error = problem; Haptics.error(); return }
        busy = true
        var body: [String: JSONValue] = ["kind": .string(kind), "name": .string(name.trimmingCharacters(in: .whitespaces))]
        if kind != "demo" { body["url"] = .string(url) }
        if kind == "home-assistant" { body["token"] = .string(token) }
        if kind == "frigate" {
            body["token"] = .string(token)
            body["username"] = .string(username)
            body["password"] = .string(password)
        }
        if kind == "jellyfin" {
            if withPassword { body["username"] = .string(username); body["password"] = .string(password) } else { body["apiKey"] = .string(jellyfinKey) }
        }
        Task {
            let added = await model.send("integrations", "POST", body)
            busy = false
            if added != nil { Haptics.success(); onAdded(); dismiss() } else { error = model.error; model.error = nil }
        }
    }
}
