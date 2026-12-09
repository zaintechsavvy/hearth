import SwiftUI

enum HomeSheet: Identifiable {
    case tile(String)
    case confirm(Device, DeviceCommand)

    var id: String {
        switch self {
        case .tile(let id): "tile:\(id)"
        case .confirm(let device, _): "confirm:\(device.id)"
        }
    }
}

/// The dashboard: the person's saved layout on the web's grid, over their background. `room` comes from the iPad sidebar.
struct HomeView: View {
    var room: String?
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage("page") private var pageId = "home"
    @State private var chosenRoom: String?
    @State private var sheet: HomeSheet? = UserDefaults.standard.string(forKey: "tile").flatMap { $0.isEmpty ? nil : HomeSheet.tile($0) }
    @State private var width: CGFloat = 0
    @State private var height: CGFloat = 0
    @State private var lock = ScrollLock()
    @State private var editor: DashboardEditor?
    /// `-welcome YES` shows the first run over any home, for screenshots and UI tests.
    @State private var welcome = UserDefaults.standard.bool(forKey: "welcome")
    /// `-ask YES` opens the assistant on launch, for screenshots and UI tests.
    @State private var asking = UserDefaults.standard.bool(forKey: "ask")
    @Namespace private var zoom

    private var shownRoom: String? { room ?? chosenRoom }
    /// The web's phone breakpoint: a narrow window, or any iPhone, which is a phone on its side too.
    private var phone: Bool { sizeClass == .compact || UIDevice.current.userInterfaceIdiom == .phone }
    private var padding: CGFloat { min(32, max(16, width * 0.04)) }
    private var gridWidth: CGFloat { min(1240, width - padding * 2) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    let welcoming = room == nil && editor == nil && (welcome || store.snapshot.map { $0.integrations.isEmpty && $0.cameras.isEmpty && tiles($0).isEmpty } == true)
                    if !welcoming { PageHeader(title: title, subtitle: subtitle) }
                    if welcoming {
                        WelcomeView { welcome = false }
                    } else if let snapshot = store.snapshot {
                        let tiles = editor?.tiles ?? tiles(snapshot)
                        if let editor, room == nil {
                            PageBar(pages: snapshot.pages, current: editor.pageId) { id in switchPage(id) }.onBackground()
                        } else if room == nil, snapshot.rooms.count > 1 {
                            RoomBar(rooms: snapshot.rooms, selection: $chosenRoom).onBackground()
                        }
                        if let error = editor?.error { Text(error).font(.footnote).foregroundStyle(.red) }
                        if tiles.isEmpty {
                            empty(snapshot)
                        } else if gridWidth > 0 {
                            DashboardGrid(tiles: tiles, snapshot: snapshot, metrics: GridMetrics(width: gridWidth), placed: editor != nil || shownRoom == nil, editor: editor, phone: phone)
                        }
                    } else if let error = store.loadError {
                        ContentUnavailableView {
                            Label("Could not load your home", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(error)
                        } actions: {
                            Button("Try again") { Task { await store.refresh() } }.buttonStyle(.glass)
                        }
                        .padding(.top, 80)
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 120)
                    }
                }
                .frame(width: max(0, gridWidth))
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, minHeight: height, alignment: .top)
                .background {
                    if editor != nil {
                        Color.clear
                            .contentShape(.rect)
                            .onTapGesture { finishEditing() }
                            .accessibilityHidden(true)
                    }
                }
            }
            .scrollDisabled(lock.locked)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { width = $0.width; height = $0.height }
            .background { Wallpaper(background: app.background, photo: app.photo) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .refreshable { await store.refresh() }
            .task(id: store.snapshot == nil) { startFromLaunch() }
            .task(id: store.snapshot?.pages.map(\.id)) { await followSchedule() }
            .sheet(item: $sheet) { sheet in
                Group {
                    switch sheet {
                    case .tile(let id): TileSheet(tileId: id, pageId: page?.id)
                    case .confirm(let device, let command): ConfirmSheet(device: device, command: command, openMethod: store.snapshot?.openMethod ?? "hold")
                    }
                }
                .environment(store)
                .navigationTransition(.zoom(sourceID: sheet.zoomID, in: zoom))
            }
            .sheet(item: Binding(get: { editor?.sheet }, set: { editor?.sheet = $0 })) { sheet in
                if let editor, let snapshot = store.snapshot {
                    switch sheet {
                    case .tile(let id): TileSettingsSheet(tileId: id, editor: editor, snapshot: snapshot)
                    case .add: AddTileSheet(editor: editor, snapshot: snapshot)
                    case .templates: TemplateSheet(editor: editor, snapshot: snapshot)
                    }
                }
            }
            .sheet(isPresented: $asking) { AssistantSheet(first: UserDefaults.standard.string(forKey: "askText")).environment(store) }
            .safeAreaInset(edge: .bottom) {
                if let undo = editor?.undo {
                    UndoBar(label: undo.label) { withAnimation(Tiles.spring) { editor?.restore() } }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(Tiles.spring, value: editor?.undo?.label)
        }
        .environment(\.openTile, EnvironmentAction { sheet = .tile($0) })
        .environment(\.confirmCommand, EnvironmentAction { sheet = .confirm($0.0, $0.1) })
        .environment(\.tileNamespace, zoom)
        .environment(\.scrollLock, lock)
        .environment(\.startEditing, EnvironmentAction { _ in if room == nil { startEditing() } })
    }

    private func startEditing() {
        guard editor == nil, let snapshot = store.snapshot, let page else { return }
        chosenRoom = nil
        withAnimation(Tiles.spring) { editor = DashboardEditor(store: store, pageId: page.id, tiles: DashboardLayout.resolve(page.layout, devices: snapshot.devices)) }
    }

    /// `-edit YES` starts editing and `-editSheet add|templates|<tile id>` opens one of its sheets, for screenshots and UI tests.
    private func startFromLaunch() {
        let defaults = UserDefaults.standard
        guard room == nil, editor == nil, store.snapshot != nil, defaults.bool(forKey: "edit") else { return }
        startEditing()
        switch defaults.string(forKey: "editSheet") {
        case "add"?: editor?.sheet = .add
        case "templates"?: editor?.sheet = .templates
        case let id? where !id.isEmpty: editor?.sheet = .tile(id)
        default: break
        }
    }

    /// Saves the page being edited, then edits another.
    private func switchPage(_ id: String) {
        guard let editor, id != editor.pageId else { return }
        Task {
            await editor.finish()
            pageId = id
            guard let snapshot = store.snapshot, let page = snapshot.pages.first(where: { $0.id == id }) else { return }
            withAnimation(Tiles.spring) { self.editor = DashboardEditor(store: store, pageId: page.id, tiles: DashboardLayout.resolve(page.layout, devices: snapshot.devices)) }
        }
    }

    /// A time-of-day page takes over when its window starts and hands back to the first page when it ends, so a page picked by hand in between stays put.
    private func followSchedule() async {
        var applied: String?
        var started = false
        while !Task.isCancelled {
            let pages = store.snapshot?.pages.map(\.id) ?? []
            let rule = PageSchedule.active(pages: pages)
            if editor == nil, !started || rule?.id != applied {
                if let rule { withAnimation(Tiles.spring) { pageId = rule.pageId } } else if started, let first = pages.first { withAnimation(Tiles.spring) { pageId = first } }
                applied = rule?.id
                started = true
            }
            try? await Task.sleep(for: .seconds(30))
        }
    }

    private func finishEditing() {
        guard let editor else { return }
        Haptics.tap()
        Task {
            await editor.finish()
            withAnimation(Tiles.spring) { self.editor = nil }
        }
    }

    private var page: DashboardPage? {
        guard let pages = store.snapshot?.pages else { return nil }
        return pages.first { $0.id == pageId } ?? pages.first
    }

    private func tiles(_ snapshot: HomeSnapshot) -> [Tile] {
        let tiles = DashboardLayout.resolve(page?.layout ?? [], devices: snapshot.devices)
        guard let shownRoom else { return tiles }
        return tiles.filter { snapshot.device($0.link)?.room == shownRoom }
    }

    private var title: String {
        if let shownRoom, room != nil { return shownRoom }
        let hour = Calendar.current.component(.hour, from: Date())
        let words = hour < 5 ? "Good evening" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        return app.account.map { "\(words), \($0.firstName)" } ?? words
    }

    private var subtitle: String {
        let date = Date().formatted(.dateTime.weekday(.wide).month(.wide).day())
        guard let devices = store.snapshot?.devices else { return date }
        let lights = devices.filter { $0.kind == "light" && $0.isOn }.count
        var parts = [date, lights == 0 ? "All lights off" : "\(lights) \(lights == 1 ? "light" : "lights") on"]
        if let current = devices.lazy.compactMap({ if case .thermostat(let e) = $0 { e.current } else { nil } }).first {
            parts.append("\(Temperature.format(current))° inside")
        }
        return parts.joined(separator: " · ")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if let editor {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add tile", systemImage: "plus") { editor.sheet = .add }
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { finishEditing() }.buttonStyle(.glassProminent).tint(.onInk)
            }
        } else if room == nil, store.snapshot != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Ask Hearth", systemImage: "sparkles") { asking = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { Haptics.tap(); startEditing() }
            }
        }
        if editor == nil, !store.live {
            ToolbarItem(placement: .topBarTrailing) {
                Image(systemName: "wifi.slash")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Not live. Changes made elsewhere show when the connection returns.")
            }
        }
        if editor == nil, let pages = store.snapshot?.pages, pages.count > 1 {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Page", selection: Binding(get: { page?.id ?? pageId }, set: { id in withAnimation(Tiles.spring) { pageId = id } })) {
                        ForEach(pages) { Text($0.name).tag($0.id) }
                    }
                } label: {
                    Label(page?.name ?? "Pages", systemImage: "rectangle.stack")
                }
            }
        }
    }

    private func empty(_ snapshot: HomeSnapshot) -> some View {
        ContentUnavailableView {
            Label(shownRoom == nil ? "Nothing on this page yet" : "Nothing in \(shownRoom ?? "")", systemImage: "square.grid.2x2")
        } description: {
            Text(shownRoom != nil ? "Add a tile for one of its devices, or give a device this room under Settings, Rooms." : snapshot.integrations.isEmpty ? "Connect Home Assistant in Settings, then add tiles." : "Tap Edit to add tiles, or start from a template.")
        }
        .padding(.top, 60)
    }
}

private extension HomeSheet {
    var zoomID: String {
        if case .tile(let id) = self { return id }
        return id
    }
}

/// Rooms as a scrolling row of glass tabs, one tap away, as on the web dashboard.
struct RoomBar: View {
    let rooms: [String]
    @Binding var selection: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    chip("All", nil)
                    ForEach(rooms, id: \.self) { chip($0, $0) }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollClipDisabled()
    }

    @ViewBuilder private func chip(_ title: String, _ value: String?) -> some View {
        let button = Button(title) {
            Haptics.tick()
            withAnimation(Tiles.spring) { selection = value }
        }
        .font(.subheadline.weight(.medium))
        if selection == value {
            button.buttonStyle(.glassProminent).tint(Color(uiColor: .label)).foregroundStyle(Color(uiColor: .systemBackground))
        } else {
            button.buttonStyle(.glass)
        }
    }
}

struct UndoBar: View {
    let label: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(label).font(.subheadline)
            Button("Undo", action: undo).font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .capsule)
        .padding(.bottom, 12)
    }
}
