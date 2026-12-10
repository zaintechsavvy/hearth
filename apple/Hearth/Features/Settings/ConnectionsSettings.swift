import SwiftUI

/// Where Hearth finds the devices: Home Assistant, a Matter server, or the demo home.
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
                    NavigationLink {
                        ItemPage(title: integration.name, facts: facts(integration, status), remove: "Remove Connection",
                                 message: "Its devices disappear from Hearth.") {
                            await model.send("integrations", "DELETE", ["id": .string(integration.id)]) { $0.integrations.removeAll { $0.id == integration.id } } != nil
                        }
                    } label: {
                        LabeledContent {
                            HStack(spacing: Space.xs) {
                                StatusDot(health: health)
                                Text(status.map(Self.status) ?? health.label).foregroundStyle(health == .down ? Color.red : .secondary).contentTransition(.numericText())
                            }
                        } label: {
                            Label {
                                TwoLine(title: integration.name, detail: integration.address ?? (integration.kind == "demo" ? "Simulated devices" : Connection.label(integration.kind)))
                            } icon: {
                                Image(systemName: integration.kind == "matter" ? "point.3.filled.connected.trianglepath.dotted" : integration.kind == "demo" ? "sparkles" : "house")
                            }
                        }
                    }
                }
                AddRow(title: "Add Connection") { adding = true }
            } footer: {
                if model.settings?.integrations.isEmpty == true { GlassFooter("Connect Home Assistant or a Matter server.") }
            }
            ErrorSection()
        }
        .calmChange(model.settings)
        .calmChange(store.snapshot?.integrations)
        .calmChange(store.live)
        .sheet(isPresented: $adding) { AddConnectionSheet().environment(model) }
    }

    private static func status(_ status: IntegrationStatus) -> String {
        !status.ok ? "Not Responding" : status.deviceCount.map { "\($0) \($0 == 1 ? "device" : "devices")" } ?? "Connected"
    }

    private func facts(_ integration: HomeSettings.Integration, _ status: IntegrationStatus?) -> [(String, String)] {
        [("Type", Connection.label(integration.kind))] + (integration.address.map { [("Address", $0)] } ?? []) + (status.map { [("Status", Self.status($0))] } ?? [])
            + (status?.error.map { [("Problem", $0)] } ?? [])
    }
}

enum Connection {
    static func label(_ kind: String) -> String {
        ["home-assistant": "Home Assistant", "matter": "Matter server", "demo": "Demo home"][kind] ?? kind
    }

    /// The server's checks, so a mistyped address or a short token is caught before Hearth tries to connect.
    static func problem(kind: String, url: String, token: String) -> String? {
        let scheme = URL(string: url)?.scheme?.lowercased(), host = URL(string: url)?.host
        switch kind {
        case "home-assistant":
            if !["http", "https"].contains(scheme ?? "") || host == nil { return "Enter a full address, like http://homeassistant.local:8123" }
            if token.count < 20 { return "Paste a long-lived access token from your Home Assistant profile." }
        case "matter":
            if !["ws", "wss"].contains(scheme ?? "") || host == nil { return "Enter a WebSocket address, like ws://homeassistant.local:5580/ws" }
        default: break
        }
        return nil
    }
}

/// Adds a connection after the server checks it answers, as the web's Add a connection does.
struct AddConnectionSheet: View {
    var onAdded: () -> Void = {}
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kind = "home-assistant"
    @State private var name = ""
    @State private var url = ""
    @State private var token = ""
    @State private var busy = false
    @State private var error: String?

    private static let kinds = ["home-assistant", "matter", "demo"]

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
                    default: Text("Simulated devices, to look around without hardware.")
                    }
                }
                Section {
                    TextField("Name", text: $name, prompt: Text(Connection.label(kind)))
                    if kind == "home-assistant" {
                        TextField("Address", text: $url, prompt: Text("http://homeassistant.local:8123")).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("Access Token", text: $token).textInputAutocapitalization(.never)
                    } else if kind == "matter" {
                        TextField("Address", text: $url, prompt: Text("ws://homeassistant.local:5580/ws")).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                } footer: {
                    if kind == "home-assistant" { Text("Make a long-lived token in Home Assistant under your profile, then Security.") }
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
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

    private func connect() {
        let url = url.trimmingCharacters(in: .whitespaces), token = token.trimmingCharacters(in: .whitespaces)
        if let problem = Connection.problem(kind: kind, url: url, token: token) { error = problem; Haptics.error(); return }
        if model.demo && kind != "demo" { error = "The demo home cannot reach your devices. Sign in to your own Hearth to connect them."; return }
        busy = true
        var body: [String: JSONValue] = ["kind": .string(kind), "name": .string(name.trimmingCharacters(in: .whitespaces))]
        if kind != "demo" { body["url"] = .string(url) }
        if kind == "home-assistant" { body["token"] = .string(token) }
        Task {
            let added = await model.send("integrations", "POST", body)
            busy = false
            if added != nil { Haptics.success(); onAdded(); dismiss() } else { error = model.error; model.error = nil }
        }
    }
}
