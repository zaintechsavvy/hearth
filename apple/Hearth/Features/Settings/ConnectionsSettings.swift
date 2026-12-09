import SwiftUI

/// Where Hearth finds the devices: Home Assistant, a Matter server, or the demo home.
struct ConnectionsSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store
    @State private var adding = UserDefaults.standard.bool(forKey: "addConnection")

    var body: some View {
        SettingsPage(title: "Connections", description: "Where Hearth finds your devices.") {
            Button("Add", systemImage: "plus") { adding = true }.buttonStyle(.settings())
        } content: {
            SettingsPanel {
                if let integrations = model.settings?.integrations, !integrations.isEmpty {
                    ForEach(integrations) { integration in
                        let status = store.snapshot?.integrations.first { $0.id == integration.id }
                        PanelRow(icon: integration.kind == "home-assistant" ? "house" : integration.kind == "matter" ? "dot.radiowaves.left.and.right" : "sparkles",
                                 title: integration.name, meta: integration.address ?? (integration.kind == "demo" ? "Simulated devices" : Connection.label(integration.kind))) {
                            if let status {
                                SettingsBadge(text: !status.ok ? "Not responding" : status.deviceCount.map { "\($0) \($0 == 1 ? "device" : "devices")" } ?? "Connected", tone: status.ok ? .success : .danger)
                            }
                            ConfirmButton(label: "Remove", prompt: "Remove \(integration.name)?") {
                                await model.send("integrations", "DELETE", ["id": .string(integration.id)]) { $0.integrations.removeAll { $0.id == integration.id } }
                            }
                        }
                    }
                } else if model.settings != nil {
                    SettingsEmpty(icon: "cpu", title: "Nothing connected yet", description: "Add Home Assistant or a Matter server, or try the demo home to look around.")
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            SettingsError()
        }
        .sheet(isPresented: $adding) { AddConnectionSheet().environment(model) }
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

    private static let kinds = [
        ("home-assistant", "Lights, switches, fans, and climate through the REST API."),
        ("matter", "Talk to Matter devices directly. The Home Assistant Matter add-on runs one."),
        ("demo", "Simulated devices to explore Hearth without hardware."),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(Self.kinds, id: \.0) { value, detail in
                        Button {
                            kind = value
                            error = nil
                        } label: {
                            HStack {
                                SettingRow(title: Connection.label(value), detail: detail)
                                Image(systemName: kind == value ? "checkmark.circle.fill" : "circle").foregroundStyle(kind == value ? Color.accentColor : .secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                } header: {
                    Text("Connection type")
                }
                Section {
                    TextField(Connection.label(kind), text: $name)
                    if kind == "home-assistant" {
                        TextField("http://homeassistant.local:8123", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("Long-lived access token", text: $token).textInputAutocapitalization(.never)
                    } else if kind == "matter" {
                        TextField("ws://homeassistant.local:5580/ws", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                } footer: {
                    switch kind {
                    case "home-assistant": Text("In Home Assistant, open your profile, then Security, then Create token.")
                    case "matter": Text("Devices it controls already appear through Home Assistant, so connect one or the other to avoid seeing them twice.")
                    default: EmptyView()
                    }
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.footnote) } header: { Text("Could not connect") }
                }
            }
            .navigationTitle("Add a connection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Connecting" : kind == "demo" ? "Add" : "Connect") { connect() }.disabled(busy)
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
