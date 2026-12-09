import SwiftUI

enum HomeSheet: Identifiable {
    case tile(String)
    case confirm(Device, DeviceCommand)
    case newScene

    var id: String {
        switch self {
        case .tile(let id): "tile:\(id)"
        case .confirm(let device, _): "confirm:\(device.id)"
        case .newScene: "scene"
        }
    }
}

/// The dashboard: the person's saved layout on the web's grid, over their background, filtered to one room from its room bar or Search.
struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.showActivity) private var showActivity
    @AppStorage("page") private var pageId = "home"
    @Environment(\.homeRoom) private var chosenRoom
    @Environment(\.homeWelcoming) private var homeWelcoming
    @State private var sheet: HomeSheet?
    /// `-tile <id>` opens a tile once the home has loaded, so it can tell a tile with a sheet from one that opens a tab.
    @State private var launchTile = UserDefaults.standard.string(forKey: "tile").flatMap { $0.isEmpty ? nil : $0 }
    @State private var width: CGFloat = 0
    @State private var height: CGFloat = 0
    @State private var safeTop: CGFloat = 0
    @State private var lock = ScrollLock()
    @State private var editor: DashboardEditor?
    /// `-welcome YES` shows the first run over any home, for screenshots and UI tests.
    @State private var welcome = UserDefaults.standard.bool(forKey: "welcome")
    @Namespace private var zoom

    private var welcoming: Bool {
        editor == nil && (welcome || store.snapshot.map { $0.integrations.isEmpty && $0.cameras.isEmpty && tiles($0).isEmpty } == true)
    }

    private var shownRoom: String? { chosenRoom.wrappedValue }
    /// The web's phone breakpoint: a narrow window, or any iPhone, which is a phone on its side too.
    private var phone: Bool { sizeClass == .compact || UIDevice.current.userInterfaceIdiom == .phone }
    /// A wall tablet uses the whole screen with the corner menu's even margin, as the web's wall does.
    private var padding: CGFloat { wall.settings.enabled ? WallCorner.inset : min(32, max(16, width * 0.04)) }
    private var gridWidth: CGFloat { wall.settings.enabled ? width - padding * 2 : min(1240, width - padding * 2) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !welcoming {
                        if wall.settings.enabled {
                            WallHeader(title: title, subtitle: subtitle, safeTop: safeTop) { HeaderStatus() }
                        } else {
                            PageHeader(title: title, subtitle: subtitle) { HeaderStatus() }
                        }
                    }
                    if welcoming {
                        WelcomeView { welcome = false }
                    } else if let snapshot = store.snapshot {
                        let tiles = editor?.tiles ?? tiles(snapshot)
                        Group {
                            if let editor {
                                EditActions(editor: editor, done: wall.settings.enabled ? { finishEditing() } : nil)
                                PageBar(pages: snapshot.pages, current: editor.pageId) { id in switchPage(id) }.onBackground()
                            } else if snapshot.rooms.count > 1, !wall.settings.enabled {
                                RoomBar(rooms: snapshot.rooms, selection: chosenRoom).onBackground()
                            }
                        }
                        .transition(.opacity.animation(.easeInOut(duration: 0.15)))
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
                .padding(.bottom, wall.settings.enabled ? WallCorner.inset : phone ? 96 : 40)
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
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeTop = $0 }
            .background { Wallpaper(background: app.background, photo: app.photo) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .toolbarVisibility(wall.settings.enabled || (editor == nil && welcoming) ? .hidden : .automatic, for: .navigationBar)
            .onChange(of: welcoming, initial: true) { _, value in homeWelcoming.wrappedValue = value }
            .refreshable { await store.refresh() }
            .task(id: store.snapshot == nil) {
                startFromLaunch()
                guard store.snapshot != nil, let id = launchTile else { return }
                launchTile = nil
                open(id)
            }
            .task(id: store.snapshot?.pages.map(\.id)) { await followSchedule() }
            .sheet(item: $sheet) { sheet in
                Group {
                    switch sheet {
                    case .tile(let id): TileSheet(tileId: id, pageId: page?.id)
                    case .confirm(let device, let command): ConfirmSheet(device: device, command: command, openMethod: store.snapshot?.openMethod ?? "hold")
                    case .newScene: SceneEditor(scene: nil)
                    }
                }
                .environment(store)
                .zoomFromTile(phone && zoomsFull(sheet) ? sheet.zoomID : nil, in: zoom)
            }
            .overlay {
                if sheet != nil, !phone { Color.black.opacity(0.2).ignoresSafeArea().allowsHitTesting(false).transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.2), value: sheet != nil)
            .sheet(item: Binding(get: { editor?.sheet }, set: { editor?.sheet = $0 })) { sheet in
                if let editor, let snapshot = store.snapshot {
                    switch sheet {
                    case .tile(let id): TileSettingsSheet(tileId: id, editor: editor, snapshot: snapshot)
                    case .add: AddTileSheet(editor: editor, snapshot: snapshot)
                    case .templates: TemplateSheet(editor: editor, snapshot: snapshot)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let editor, let picked = editor.selected {
                    SelectBar(count: picked.count, all: picked.count == editor.tiles.count) {
                        editor.selected = picked.count == editor.tiles.count ? [] : Set(editor.tiles.map(\.id))
                    } remove: {
                        withAnimation(Tiles.spring) { editor.removeSelected() }
                    }
                    .transition(.opacity)
                } else if let undo = editor?.undo {
                    UndoBar(label: undo.label) { withAnimation(Tiles.spring) { editor?.restore() } }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(Tiles.spring, value: editor?.undo?.label)
            .animation(Tiles.fade, value: editor?.selected == nil)
        }
        .environment(\.openTile, EnvironmentAction { open($0) })
        .environment(\.confirmCommand, EnvironmentAction { sheet = .confirm($0.0, $0.1) })
        .environment(\.tileNamespace, zoom)
        .environment(\.scrollLock, lock)
        .environment(\.startEditing, EnvironmentAction { _ in startEditing() })
    }

    /// Only a sheet that opens full height covers its tile, so only that one zooms out of it.
    private func zoomsFull(_ sheet: HomeSheet) -> Bool {
        guard case .tile(let id) = sheet, let snapshot = store.snapshot else { return false }
        return snapshot.device(tiles(snapshot).first { $0.id == id }?.link)?.kind == "thermostat"
    }

    /// Activity has nothing to control, so opening it goes to the Activity tab.
    private func open(_ tileId: String) {
        if store.snapshot.flatMap({ tiles($0).first { $0.id == tileId } })?.kind == "activity" { showActivity(()) } else { sheet = .tile(tileId) }
    }

    private func startEditing() {
        guard editor == nil, let snapshot = store.snapshot, let page else { return }
        chosenRoom.wrappedValue = nil
        withAnimation(Tiles.spring) { editor = DashboardEditor(store: store, pageId: page.id, tiles: DashboardLayout.resolve(page.layout, devices: snapshot.devices)) }
    }

    /// `-edit YES` starts editing and `-editSheet add|templates|<tile id>` opens one of its sheets, for screenshots and UI tests.
    private func startFromLaunch() {
        let defaults = UserDefaults.standard
        guard editor == nil, store.snapshot != nil, defaults.bool(forKey: "edit") else { return }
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
        let hour = Calendar.current.component(.hour, from: WallClock.now)
        let words = hour < 5 ? "Good evening" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        guard !wall.settings.enabled else { return words }
        return app.account.map { "\(words), \($0.firstName)" } ?? words
    }

    private var subtitle: String {
        let date = wall.settings.enabled ? WallClock.now.formatted(.dateTime.weekday(.wide).month(.wide).day()) : nil
        guard let devices = store.snapshot?.devices else { return date ?? "" }
        let lights = devices.filter { $0.kind == "light" && $0.isOn }.count
        var parts = [date, lights == 0 ? "All lights off" : "\(lights) \(lights == 1 ? "light" : "lights") on"].compactMap(\.self)
        if let current = devices.lazy.compactMap({ if case .thermostat(let e) = $0 { e.current } else { nil } }).first {
            parts.append("\(Temperature.format(current))° inside")
        }
        return parts.joined(separator: " · ")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if editor != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { finishEditing() }
                    .buttonStyle(.glassProminent)
                    .tint(.primary)
                    .foregroundStyle(Color(uiColor: .systemBackground))
            }
        } else if store.snapshot != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("A tile", systemImage: "square.grid.2x2") { startEditing(); editor?.sheet = .add }
                    Button("A scene", systemImage: "theatermasks") { sheet = .newScene }
                    Button("A template", systemImage: "rectangle.3.group") { startEditing(); editor?.sheet = .templates }
                } label: {
                    Label("Add", systemImage: "plus")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { Haptics.tap(); startEditing() }
            }
        }
        if editor == nil, let pages = store.snapshot?.pages, pages.count > 1 {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Page", selection: Binding(get: { page?.id ?? pageId }, set: { id in withAnimation(Tiles.spring) { pageId = id } })) {
                        ForEach(pages) { Text($0.name).tag($0.id) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(page?.name ?? "Pages")
                        Image(systemName: "chevron.down").font(.caption.weight(.medium))
                    }
                }
                .accessibilityLabel("Page: \(page?.name ?? "")")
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

private extension View {
    /// A sheet zooms out of its tile only where it covers the tile; on iPad the tile would sit hidden beside it.
    @ViewBuilder func zoomFromTile(_ id: String?, in namespace: Namespace.ID) -> some View {
        if let id { navigationTransition(.zoom(sourceID: id, in: namespace)) } else { self }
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

/// What editing offers beside the page, as the web's header does: picking several tiles, a template, and adding a tile.
struct EditActions: View {
    let editor: DashboardEditor
    /// On a wall tablet, which hides the navigation bar, Done sits here instead.
    var done: (() -> Void)?

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if editor.selected != nil {
                    Button("Cancel") { editor.selected = nil }.buttonStyle(.glass)
                } else {
                    if !editor.tiles.isEmpty { Button("Select", systemImage: "checklist") { editor.selected = [] }.buttonStyle(.glass) }
                    Button("Templates", systemImage: "rectangle.3.group") { editor.sheet = .templates }.buttonStyle(.glass)
                    Button("Add tile", systemImage: "plus") { editor.sheet = .add }.buttonStyle(.glass)
                }
                if let done { Button("Done", action: done).buttonStyle(.glassProminent).tint(.primary).foregroundStyle(Color(uiColor: .systemBackground)) }
            }
            .font(.subheadline.weight(.medium))
        }
    }
}

/// Select mode's actions: how many tiles are picked, picking all or none, and deleting them.
struct SelectBar: View {
    let count: Int
    let all: Bool
    let toggleAll: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(count == 0 ? "Tap tiles to select them" : "\(count) selected").font(.subheadline)
            Button(all ? "Select none" : "Select all", action: toggleAll).font(.subheadline.weight(.medium))
            Button("Delete", systemImage: "trash", role: .destructive, action: remove)
                .font(.subheadline.weight(.medium))
                .disabled(count == 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .capsule)
        .padding(.bottom, 12)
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
