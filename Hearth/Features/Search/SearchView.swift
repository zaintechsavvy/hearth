import SwiftUI

/// One search for everything, as the web's command menu: switch a device, run a scene, open a room or a page, or ask Hearth.
struct SearchView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(\.selectTab) private var selectTab
    @AppStorage("page") private var pageId = "home"
    @State private var query = UserDefaults.standard.string(forKey: "search") ?? ""
    @State private var asking: String?
    @State private var error: String?

    private var terms: [String] { Search.terms(query) }

    var body: some View {
        NavigationStack {
            List {
                let snapshot = store.snapshot
                let devices = (snapshot?.devices ?? []).filter { Search.matches([$0.name, $0.room, Search.kindWords($0.kind), $0.state.text], terms) }
                let scenes = (snapshot?.scenes ?? []).filter { Search.matches(["scene", $0.name], terms) }
                let rooms = (snapshot?.rooms ?? []).filter { Search.matches(["room", $0], terms) }
                let pages = (snapshot?.pages ?? []).filter { Search.matches(["page", "dashboard", $0.name], terms) }
                if !query.isEmpty, store.snapshot?.integrations.isEmpty == false {
                    Section {
                        Button { asking = query } label: { Label("Ask Hearth \u{201C}\(query)\u{201D}", systemImage: "sparkles") }
                    }
                }
                if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                if !devices.isEmpty {
                    Section("Devices") {
                        ForEach(devices) { device in
                            HStack(spacing: 12) {
                                Image(systemName: TileIcons.stateSymbol(device, icon: TileIcons.defaultStyle(device).icon))
                                    .symbolVariant(device.state.active ? .fill : .none)
                                    .foregroundStyle(device.state.active ? Color.tile(TileIcons.defaultStyle(device).color) : .secondary)
                                    .frame(width: 28)
                                SettingRow(title: device.name, detail: [device.room, device.state.text].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")) {
                                    if let action = Search.action(device) {
                                        Button(action.label) { send(device, action.command) }.buttonStyle(.glass).controlSize(.small)
                                    }
                                }
                            }
                        }
                    }
                }
                if !scenes.isEmpty {
                    Section("Scenes") {
                        ForEach(scenes) { scene in
                            Button { run(scene) } label: { Label("Run \(scene.name)", systemImage: TileIcons.symbol(scene.icon ?? "clapperboard")) }
                        }
                    }
                }
                if !rooms.isEmpty {
                    Section("Rooms") {
                        ForEach(rooms, id: \.self) { room in
                            NavigationLink { HomeView(room: room) } label: { Label(room, systemImage: "square.split.bottomrightquarter") }
                        }
                    }
                }
                if pages.count > 1 || (!terms.isEmpty && !pages.isEmpty) {
                    Section("Pages") {
                        ForEach(pages) { page in
                            Button { pageId = page.id; selectTab(.home) } label: { Label("Go to \(page.name)", systemImage: "rectangle.stack") }
                        }
                    }
                }
                if !terms.isEmpty, devices.isEmpty, scenes.isEmpty, rooms.isEmpty, pages.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Devices, scenes, rooms, and pages")
        }
        .sheet(item: Binding(get: { asking.map(Question.init) }, set: { asking = $0?.text })) { question in
            AssistantSheet(first: question.text).environment(store)
        }
    }

    private struct Question: Identifiable {
        var text: String
        var id: String { text }
    }

    private func send(_ device: Device, _ command: DeviceCommand) {
        Haptics.tap()
        Task {
            do { try await store.send(device, command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }

    private func run(_ scene: HearthScene) {
        Haptics.tap()
        Task {
            do { _ = try await store.run(scene); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

extension EnvironmentValues {
    @Entry var selectTab = EnvironmentAction<AppTab> { _ in }
}
