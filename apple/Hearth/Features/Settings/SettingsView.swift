import SwiftUI

enum ThemePreference: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @AppStorage("theme") private var theme = ThemePreference.system
    @State private var confirmingSignOut = false
    /// `-settings rooms` opens Rooms on launch, for screenshots and UI tests.
    @State private var path = UserDefaults.standard.string(forKey: "settings") == "rooms" ? ["rooms"] : []

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    LabeledContent("Hearth", value: store.isDemo ? "Demo home on this device" : app.server.replacingOccurrences(of: "https://", with: ""))
                    LabeledContent("Connection") {
                        HStack(spacing: 6) {
                            Circle().fill(store.live ? Color.green : Color.orange).frame(width: 8, height: 8)
                            Text(store.live ? "Live" : "Reconnecting")
                        }
                    }
                    NavigationLink("Rooms", value: "rooms")
                    if let integrations = store.snapshot?.integrations, !integrations.isEmpty {
                        ForEach(integrations, id: \.id) { integration in
                            LabeledContent(integration.name, value: integration.ok ? "Connected" : integration.error ?? "Not answering")
                        }
                    }
                } header: {
                    Text("Your home")
                } footer: {
                    Text("Layouts, rooms, scenes, and Activity are shared with Hearth on the web.")
                }

                if store.isDemo {
                    Section {
                        Button("Ring the doorbell", systemImage: "bell.and.waves.left.and.right") { Task { await DemoCameras.ring(store) } }
                    } header: {
                        Text("Demo")
                    } footer: {
                        Text("Shows what happens when someone rings: the front door camera, full screen.")
                    }
                }

                Section("Account") {
                    if let account = app.account {
                        LabeledContent("Name", value: account.name)
                        LabeledContent("Email", value: account.email)
                    }
                    Button(store.isDemo ? "Leave the demo home" : "Sign out") { confirmingSignOut = true }
                        .confirmationDialog(store.isDemo ? "Leave the demo home?" : "Sign out of Hearth?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                            Button(store.isDemo ? "Leave" : "Sign out") { Task { await app.signOut() } }
                        }
                }

                Section {
                    Picker("Theme", selection: $theme) {
                        ForEach(ThemePreference.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("Your background comes from Hearth on the web, so every screen matches.")
                }

                WallSettingsLink()

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationDestination(for: String.self) { _ in RoomsView() }
        }
    }
}
