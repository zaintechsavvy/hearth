import SwiftUI

enum HomeSheet: Identifiable {
    case tile(String)
    case ask

    var id: String {
        switch self {
        case .tile(let id): "tile:\(id)"
        case .ask: "ask"
        }
    }
}

/// The dashboard: the person's saved layout on the web's grid, over their background, filtered to one room from its room bar.
struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.showActivity) private var showActivity
    @AppStorage("page") private var pageId = "home"
    @Environment(\.homeRoom) private var chosenRoom
    @Environment(\.homeWelcoming) private var homeWelcoming
    @Environment(\.homeEditing) private var homeEditing
    @State private var sheet: HomeSheet?
    @State private var expanded: HomeSheet?
    @State private var tileFrames = TileFrames()
    /// `-tile <id>` opens a tile once the home has loaded, so it can tell a tile with a sheet from one that opens a tab.
    @State private var launchTile = UserDefaults.standard.string(forKey: "tile").flatMap { $0.isEmpty ? nil : $0 }
    @State private var width: CGFloat = 0
    @State private var height: CGFloat = 0
    @State private var safeTop: CGFloat = 0
    @State private var lock = ScrollLock()
    @State private var editor: DashboardEditor?
    @State private var position = ScrollPosition(idType: String.self)
    @State private var scrollY: CGFloat = 0
    @State private var gridTop: CGFloat = 0
    @State private var pageCount = 1
    @State private var shownPage = 0
    @State private var snaps = 0
    /// The first run, while a home has no connection and nothing on its dashboard. `-welcome YES` or `-welcome template`
    /// shows it over any home, for screenshots and UI tests.
    @State private var setup = ["YES", "template"].contains(UserDefaults.standard.string(forKey: "welcome"))
    @Namespace private var zoom
    @State private var openAction = StableAction<String>()
    @State private var editAction = StableAction<String>()

    private var welcoming: Bool { editor == nil && setup }
    private var unset: Bool { store.snapshot.map { $0.integrations.isEmpty && $0.cameras.isEmpty && tiles($0).isEmpty } == true }

    private var shownRoom: String? { chosenRoom.wrappedValue }
    /// The web's phone breakpoint: a narrow window, or any iPhone, which is a phone on its side too.
    private var phone: Bool { sizeClass == .compact || UIDevice.current.userInterfaceIdiom == .phone }
    private var padding: CGFloat { wall.settings.enabled ? WallCorner.inset : Space.margin(width) }
    private var gridWidth: CGFloat { wall.settings.enabled ? width - padding * 2 : min(1240, width - padding * 2) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    if !welcoming {
                        if wall.settings.enabled {
                            WallHeader(title: title, subtitle: subtitle, safeTop: safeTop) { HeaderStatus() }
                        } else {
                            PageHeader(title: title, subtitle: subtitle) { HeaderStatus() }
                        }
                    }
                    if welcoming, store.snapshot != nil {
                        SetupView { withAnimation(Motion.gentle) { setup = false } }
                            .transition(.opacity)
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
                        .transition(.opacity.animation(Motion.fade))
                        if let error = editor?.error { Text(error).font(.footnote).foregroundStyle(.red) }
                        Group {
                            if tiles.isEmpty {
                                empty(snapshot)
                            } else if gridWidth > 0 {
                                let grid = DashboardGrid(tiles: tiles, snapshot: snapshot, metrics: GridMetrics(width: gridWidth), placed: editor != nil || shownRoom == nil, editor: editor, phone: phone,
                                                         paging: phone || editor != nil ? nil : paging, pages: $pageCount)
                                if phone { grid } else { pager(grid) }
                            }
                        }
                        .transition(Motion.arrive)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("dashboard")).minY } action: { old, new in
                            gridTop = new
                            hold(by: new - old)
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
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 120).transition(.opacity)
                    }
                }
                .coordinateSpace(.named("dashboard"))
                .animation(Motion.gentle, value: store.snapshot == nil)
                .animation(Tiles.spring, value: shownRoom)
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
            .scrollTargetBehavior(RowSnap(top: phone && editor == nil ? gridTop : nil, step: rowStep))
            .onScrollPhaseChange { old, new in if phone, new == .idle, [.decelerating, .animating].contains(old) { snaps += 1 } }
            .haptic(.impact(weight: .light), trigger: snaps)
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in scrollY = y }
            .scrollEdgeEffectStyle(editor == nil ? nil : .soft, for: .top)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { width = $0.width; height = $0.height }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeTop = $0 }
            .background { Wallpaper(background: app.background, photo: app.photo) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .toolbarVisibility(wall.settings.enabled || (editor == nil && welcoming) ? .hidden : .automatic, for: .navigationBar)
            .onChange(of: welcoming, initial: true) { _, value in homeWelcoming.wrappedValue = value }
            .onChange(of: unset, initial: true) { _, value in if value { setup = true } }
            // The tab bar leaves once the touch that started editing lifts: hiding it under a finger cancels the drag.
            .onChange(of: editor != nil && !lock.locked) { _, value in
                if value || editor == nil { withAnimation(Tiles.spring) { homeEditing.wrappedValue = value } }
            }
            .task(id: editor?.added) { await reveal(editor?.added) }
            .refreshes { await store.refresh() }
            .task(id: store.snapshot == nil) {
                startFromLaunch()
                guard store.snapshot != nil else { return }
                if UserDefaults.standard.bool(forKey: "ask") { sheet = .ask }
                guard let id = launchTile else { return }
                launchTile = nil
                open(id)
            }
            .task(id: store.snapshot?.pages.map(\.id)) { await followSchedule() }
            .sheet(item: $sheet) { sheet in
                Group {
                    switch sheet {
                    case .tile(let id): TileSheet(tileId: id, pageId: page?.id)
                    case .ask: AssistantSheet()
                    }
                }
                .environment(store)
            }
            .fullScreenCover(item: $expanded) { expanded in
                if case .tile(let id) = expanded {
                    ThermostatScreen(tileId: id, pageId: page?.id) { present(nil) }
                        .environment(store)
                        .environment(app)
                        .environment(\.tileFrames, tileFrames)
                        .presentationBackground(.clear)
                }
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
        .haptic(trigger: editor != nil) { _, editing in .impact(weight: editing ? .medium : .light) }
        .environment(\.openTile, openAction { open($0) })
        .environment(\.tileNamespace, zoom)
        .environment(\.tileFrames, tileFrames)
        .environment(\.scrollLock, lock)
        .environment(\.startEditing, editAction { _ in startEditing() })
    }

    private var rowStep: CGFloat {
        let metrics = GridMetrics(width: gridWidth)
        return (gridWidth - CGFloat(metrics.columns - 1) * metrics.gap) / CGFloat(metrics.columns) * metrics.rowScale + metrics.gap
    }

    /// A tablet's pages: as many rows as fit under the header, the full width apart so each swipe lands on the next.
    private var paging: GridPaging {
        let room = height - gridTop - (wall.settings.enabled ? WallCorner.inset : 40) - PageDots.height
        return GridPaging(rows: max(1, Int((room + GridMetrics(width: gridWidth).gap) / rowStep)), width: gridWidth, stride: width)
    }

    /// Swipes a tablet's grid a page at a time, from edge to edge of the screen. Editing lays every page out down the
    /// screen instead, so a tile can be dragged anywhere on the dashboard.
    private func pager(_ grid: DashboardGrid) -> some View {
        let side = (width - gridWidth) / 2
        return VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                grid
                    .frame(width: editor == nil ? nil : gridWidth)
                    .padding(.horizontal, side)
                    .background { if editor != nil { Color.clear.contentShape(.rect).onTapGesture { finishEditing() }.accessibilityHidden(true) } }
            }
            .scrollTargetBehavior(.paging)
            .scrollDisabled(lock.locked || editor != nil)
            .scrollClipDisabled()
            .onScrollGeometryChange(for: Int.self) { Int(($0.contentOffset.x / max(1, $0.containerSize.width)).rounded()) } action: { _, new in shownPage = new }
            .haptic(.impact(weight: .light), trigger: shownPage)
            .padding(.horizontal, -side)
            if editor == nil, pageCount > 1 { PageDots(count: pageCount, current: shownPage) }
        }
    }

    /// The thermostat's full screen animates itself out of its tile and back, so the cover comes and goes without the
    /// system's slide.
    private func present(_ next: HomeSheet?) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { expanded = next }
    }

    /// Activity has nothing to control, so opening it goes to the Activity tab; a thermostat grows out of its tile to
    /// fill the screen.
    private func open(_ tileId: String) {
        guard let snapshot = store.snapshot, let tile = tiles(snapshot).first(where: { $0.id == tileId }) else { return sheet = .tile(tileId) }
        if tile.kind == "activity" { showActivity(()) } else if snapshot.device(tile.link)?.kind == "thermostat" { present(.tile(tileId)) } else { sheet = .tile(tileId) }
    }

    private func startEditing() {
        guard editor == nil, let snapshot = store.snapshot, let page else { return }
        withAnimation(Tiles.spring) {
            chosenRoom.wrappedValue = nil
            editor = DashboardEditor(store: store, pageId: page.id, tiles: DashboardLayout.resolve(page.layout, devices: snapshot.devices))
        }
    }

    /// Keeps the grid where it is on screen while the rows above it change, as editing swaps the room bar for its
    /// actions, unless the page is at its top. A geometry change runs outside any animation, so the scroll waits for
    /// the next turn of the run loop to ride the same spring as the rows.
    private func hold(by change: CGFloat) {
        guard scrollY > 1, abs(change) > 0.5 else { return }
        let target = scrollY + change
        Task { withAnimation(Tiles.spring) { position.scrollTo(y: target) } }
    }

    /// Scrolls a tile just added into view once its sheet has gone, then lets its outline fade.
    private func reveal(_ id: String?) async {
        guard let id else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        withAnimation(Tiles.spring) { position.scrollTo(id: id, anchor: .center) }
        try? await Task.sleep(for: .seconds(1.4))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.6)) { editor?.added = nil }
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

    /// Done and Edit share one item, so the bar swaps its label rather than its glass.
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if store.snapshot != nil {
            if editor == nil, let pages = store.snapshot?.pages, pages.count > 1 {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Page", selection: Binding(get: { page?.id ?? pageId }, set: { id in withAnimation(Tiles.spring) { pageId = id } })) {
                            ForEach(pages) { Text($0.name).tag($0.id) }
                        }
                    } label: {
                        HStack(spacing: Space.xxs) {
                            Text(page?.name ?? "Pages").font(.body.weight(.medium))
                            Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, Space.xxs)
                    }
                    .accessibilityLabel("Page: \(page?.name ?? "")")
                }
            }
            if editor == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Ask Hearth", systemImage: "sparkles") { sheet = .ask }
                        .accessibilityIdentifier("askHearth")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if editor != nil {
                    Button("Done") { finishEditing() }
                        .buttonStyle(.glassProminent)
                        .tint(.primary)
                        .foregroundStyle(Color(uiColor: .systemBackground))
                } else {
                    Button("Edit") { startEditing() }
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

/// Which of a tablet dashboard's pages is showing.
struct PageDots: View {
    static let height: CGFloat = 28
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Circle().fill(Color.white.opacity(index == current ? 0.95 : 0.4)).frame(width: 7, height: 7)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height, alignment: .bottom)
        .animation(Motion.fade, value: current)
        .accessibilityElement()
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}

/// Lets a fling on a phone come to rest with a row of tiles at the top, from the first row down; above it, and at the
/// end of the page, the scroll stops where it would.
struct RowSnap: ScrollTargetBehavior {
    var top: CGFloat?
    var step: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard let top, step > 0 else { return }
        let y = target.rect.minY
        guard y > top - step / 2, y < context.contentSize.height - context.containerSize.height else { return }
        target.rect.origin.y = top + ((y - top) / step).rounded() * step
    }
}
