import SwiftUI

/// RTSP cameras, added to Home Assistant so it streams them, or sent through a go2rtc relay.
struct CamerasSettings: View {
    @Environment(SettingsModel.self) private var model
    @State private var adding = false
    @State private var relay = ""
    @State private var relaySaved = false

    var body: some View {
        Form {
            let settings = model.settings
            if let settings, settings.homeAssistants.isEmpty { relaySection }
            Section {
                if let cameras = settings?.cameras, !cameras.isEmpty {
                    ForEach(cameras) { camera in
                        HStack(spacing: 12) {
                            Image(systemName: "video").frame(width: 28).foregroundStyle(.secondary)
                            SettingRow(title: camera.name, detail: camera.host)
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) {
                                Task { await model.send("cameras", "DELETE", ["id": .string(camera.id)]) { $0.cameras.removeAll { $0.id == camera.id } } }
                            }
                        }
                    }
                } else if settings != nil {
                    ContentUnavailableView("No cameras yet", systemImage: "video", description: Text("Add an RTSP camera with its address, username, and password."))
                }
            } footer: {
                Text(settings?.homeAssistants.isEmpty == false ? "RTSP cameras, streamed by Home Assistant." : "RTSP cameras, streamed by your go2rtc relay.")
            }
            if let settings, !settings.homeAssistants.isEmpty { MoreOptions { relayRows } }
            SettingsError()
        }
        .navigationTitle("Cameras")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Add", systemImage: "plus") { adding = true } } }
        .sheet(isPresented: $adding) { AddCameraSheet().environment(model) }
        .onAppear { relay = model.settings?.relayUrl ?? "" }
    }

    private var relaySection: some View {
        Section { relayRows } footer: { Text(relaySaved ? "Connected. Cameras will stream through this relay." : "The go2rtc address, reachable from this server.") }
    }

    @ViewBuilder private var relayRows: some View {
        TextField("http://192.168.1.10:1984", text: $relay).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        Button(relaySaved ? "Saved" : "Save stream relay") {
            let url = relay
            Task { relaySaved = await model.send("cameras", "PUT", ["url": .string(url)]) { $0.relayUrl = url } != nil }
        }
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
                if !homeAssistants.isEmpty {
                    Picker("Stream it through", selection: $via) {
                        ForEach(homeAssistants) { Text(homeAssistants.count > 1 ? $0.name : "Home Assistant").tag($0.id) }
                        Text("go2rtc relay").tag("")
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    TextField("Front door", text: $name)
                    TextField("rtsp://192.168.1.20:554/stream1", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("Find the RTSP address in your camera's app or manual. Leave the username and password out of it.")
                }
                Section {
                    TextField("Username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password)
                } footer: {
                    Text(via.isEmpty ? "Credentials are encrypted and only shared with your stream relay." : "Home Assistant checks the stream, then keeps the camera and its password.")
                }
                if let error = model.error { Section { Text(error).foregroundStyle(.red).font(.footnote) } header: { Text("Could not add the camera") } }
            }
            .navigationTitle("Add a camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.error = nil; dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(busy ? "Adding" : "Add") { add() }.disabled(busy || name.isEmpty || url.isEmpty) }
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
