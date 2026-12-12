import SwiftUI

/// RTSP cameras, added to Home Assistant so it streams them, or sent through a go2rtc relay.
struct CamerasSettings: View {
    @Environment(SettingsModel.self) private var model
    @State private var adding = false

    var body: some View {
        let settings = model.settings
        GlassForm {
            Section {
                ForEach(settings?.cameras ?? []) { camera in
                    NavigationLink {
                        ItemPage(title: camera.name, facts: [("Address", camera.host)], remove: "Remove Camera") {
                            await model.send("cameras", "DELETE", ["id": .string(camera.id)]) { $0.cameras.removeAll { $0.id == camera.id } } != nil
                        }
                    } label: {
                        Label { TwoLine(title: camera.name, detail: camera.host) } icon: { Image(systemName: "video") }
                    }
                }
                if !model.demo { AddRow(title: "Add Camera") { adding = true } }
            } footer: {
                if model.demo { GlassFooter(SettingsModel.demoNote) } else if settings?.cameras.isEmpty == true { GlassFooter("Add an RTSP camera with its address and sign-in.") }
            }
            if settings != nil, !model.demo { RelaySection() }
            ErrorSection()
            HomeKitSettings()
        }
        .calmChange(model.settings)
        .sheet(isPresented: $adding) { AddCameraSheet().environment(model) }
    }
}

/// The go2rtc relay cameras stream through when Home Assistant does not.
private struct RelaySection: View {
    @Environment(SettingsModel.self) private var model
    @State private var relay = ""
    @State private var busy = false

    var body: some View {
        let saved = model.settings?.relayUrl ?? ""
        Section {
            TextField("Address", text: $relay, prompt: Text("http://192.168.1.10:1984")).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            if relay.trimmingCharacters(in: .whitespaces) != saved {
                Button("Save Relay") {
                    let url = relay.trimmingCharacters(in: .whitespaces)
                    busy = true
                    Task {
                        if await model.send("cameras", "PUT", ["url": .string(url)], demo: { $0.relayUrl = url }) != nil { Haptics.success() }
                        busy = false
                    }
                }
                .disabled(busy)
            }
        } header: {
            GlassHeader("Stream Relay")
        } footer: {
            GlassFooter(model.settings?.homeAssistants.isEmpty != false && saved.isEmpty ? "Add your go2rtc relay, reachable from your Hearth server, to stream cameras through it." : "The go2rtc address, reachable from your Hearth server.")
        }
        .onAppear { relay = saved }
    }
}

private struct AddCameraSheet: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var via = ""
    @State private var name = ""
    @State private var url = ""
    @State private var username = ""
    @State private var password = ""
    @State private var busy = false

    var body: some View {
        let homeAssistants = model.settings?.homeAssistants ?? []
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Front Door"))
                    TextField("RTSP Address", text: $url, prompt: Text("rtsp://192.168.1.20:554/stream1")).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("From the camera's app or manual, without the username and password.")
                }
                Section {
                    TextField("Username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password)
                } footer: {
                    Text(via.isEmpty ? "Encrypted, and shared only with your stream relay." : "Home Assistant checks the stream, then keeps the camera.")
                }
                if !homeAssistants.isEmpty {
                    Section {
                        Picker("Stream Through", selection: $via) {
                            ForEach(homeAssistants) { Text(homeAssistants.count > 1 ? $0.name : "Home Assistant").tag($0.id) }
                            Text("go2rtc Relay").tag("")
                        }
                    }
                }
                ErrorSection()
            }
            .calmChange(via)
            .calmChange(model.error)
            .navigationTitle("Add Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.error = nil; dismiss() } }
                ToolbarItem(placement: .confirmationAction) { if busy { ProgressView() } else { Button("Add") { add() }.disabled(name.isEmpty || url.isEmpty) } }
            }
            .onAppear { via = homeAssistants.first?.id ?? "" }
        }
    }

    private func add() {
        busy = true
        let name = name.trimmingCharacters(in: .whitespaces), url = url.trimmingCharacters(in: .whitespaces)
        var body: [String: JSONValue] = ["name": .string(name), "url": .string(url), "username": .string(username), "password": .string(password)]
        if !via.isEmpty { body["integrationId"] = .string(via) }
        Task {
            let done = await model.send("cameras", "POST", body) { $0.cameras.append(.init(id: UUID().uuidString, name: name, host: URL(string: url)?.host ?? url)) }
            busy = false
            if done != nil { dismiss() }
        }
    }
}
