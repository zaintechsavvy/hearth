import SwiftUI

/// One search for everything, as the web's command menu: every row is the thing it does, and Ask Hearth sits on top for anything else.
struct SearchView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(\.selectTab) private var selectTab
    @Environment(\.homeRoom) private var homeRoom
    @AppStorage("page") private var pageId = "home"
    @State private var query = UserDefaults.standard.string(forKey: "search") ?? ""
    @State private var asking: Question? = UserDefaults.standard.bool(forKey: "ask") ? Question(text: UserDefaults.standard.string(forKey: "askText") ?? "") : nil
    @State private var error: String?
    @FocusState private var typing: Bool

    private var terms: [String] { Search.terms(query) }

    private static let places: [(String, String, AppTab, String)] = [
        ("Activity", "waveform.path.ecg", .activity, "history log timeline"),
        ("Automations", "point.3.connected.trianglepath.dotted", .automations, "rules schedule routine"),
        ("Settings", "gearshape", .settings, "account rooms cameras appearance"),
    ]

    var body: some View {
        NavigationStack {
            List {
                let snapshot = store.snapshot
                let devices = (snapshot?.devices ?? []).filter { Search.matches([$0.name, $0.room, Search.kindWords($0.kind), $0.state.text], terms) }
                let actionable = devices.filter { Search.action($0) != nil }
                let others = terms.isEmpty ? [] : devices.filter { Search.action($0) == nil }
                let scenes = (snapshot?.scenes ?? []).filter { Search.matches(["scene", $0.name], terms) }
                let rooms = (snapshot?.rooms ?? []).filter { Search.matches(["room", $0], terms) }
                let pages = (snapshot?.pages ?? []).filter { Search.matches(["page", "dashboard", $0.name], terms) }
                let places = terms.isEmpty ? [] : Self.places.filter { Search.matches([$0.0, $0.3], terms) }

                Text("Search")
                    .font(.largeTitle.bold())
                    .onBackground()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 12, leading: 4, bottom: 0, trailing: 4))
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Devices, scenes, rooms, and pages", text: $query)
                        .focused($typing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .accessibilityIdentifier("searchField")
                    if !query.isEmpty {
                        Button("Clear", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .glassEffect(.regular.interactive(), in: .capsule)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                Section {
                    row(query.isEmpty ? "Ask Hearth" : "Ask Hearth \u{201C}\(query)\u{201D}", "sparkles", detail: query.isEmpty ? "Say what you want done" : nil) { asking = Question(text: query) }
                }
                if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                if !actionable.isEmpty || !others.isEmpty {
                    Titled("Devices") {
                        ForEach(actionable) { device in
                            if let action = Search.action(device) {
                                row("\(action.label) \(device.name)", symbol(device), detail: device.room) { send(device, action.command) }
                            }
                        }
                        ForEach(others) { device in
                            label(device.name, symbol(device), detail: [device.room, device.state.text].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · "))
                        }
                    }
                }
                if !scenes.isEmpty {
                    Titled("Scenes") {
                        ForEach(scenes) { scene in
                            row("Run \(scene.name)", TileIcons.symbol(scene.icon ?? "clapperboard"), detail: scene.actions.count == 1 ? "1 step" : "\(scene.actions.count) steps") { run(scene) }
                        }
                    }
                }
                if !rooms.isEmpty {
                    Titled("Rooms") {
                        ForEach(rooms, id: \.self) { room in
                            row("Open \(room)", "door.left.hand.open", detail: nil) {
                                homeRoom.wrappedValue = room
                                selectTab(.home)
                            }
                        }
                    }
                }
                if pages.count > 1 || (!terms.isEmpty && !pages.isEmpty) {
                    Titled("Pages") {
                        ForEach(pages) { page in
                            row("Go to \(page.name)", "square.grid.2x2", detail: nil) {
                                pageId = page.id
                                homeRoom.wrappedValue = nil
                                selectTab(.home)
                            }
                        }
                    }
                }
                if !places.isEmpty {
                    Titled("Go to") {
                        ForEach(places, id: \.0) { place in row(place.0, place.1, detail: nil) { selectTab(place.2) } }
                    }
                }
                if !terms.isEmpty, devices.isEmpty, scenes.isEmpty, rooms.isEmpty, pages.isEmpty, places.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing matches", systemImage: "magnifyingglass")
                    } description: {
                        Text("Ask Hearth above can still do it.")
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background { Wallpaper(background: app.background, photo: app.photo) }
            .navigationTitle("Search")
            .toolbar(.hidden, for: .navigationBar)
            .scrollDismissesKeyboard(.immediately)
            .animation(Motion.snappy, value: terms)
        }
        .sheet(item: $asking) { question in
            AssistantSheet(first: question.text.isEmpty ? nil : question.text).environment(store)
        }
    }

    private struct Question: Identifiable {
        var text: String
        var id: String { text }
    }

    private func symbol(_ device: Device) -> String { TileIcons.stateSymbol(device, icon: TileIcons.defaultStyle(device).icon) }

    private func row(_ title: String, _ symbol: String, detail: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) { label(title, symbol, detail: detail) }
            .foregroundStyle(.primary)
    }

    private func label(_ title: String, _ symbol: String, detail: String?) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).symbolVariant(.none).foregroundStyle(.secondary).frame(width: 24)
            Text(title).lineLimit(1)
            if let detail, !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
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

/// A list section whose title reads on the wallpaper behind it.
private struct Titled<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        Section { content } header: { Text(title).onBackground() }
    }
}

extension EnvironmentValues {
    @Entry var selectTab = EnvironmentAction<AppTab> { _ in }
    @Entry var homeRoom: Binding<String?> = .constant(nil)
    @Entry var homeWelcoming: Binding<Bool> = .constant(false)
    @Entry var homeEditing: Binding<Bool> = .constant(false)
}
