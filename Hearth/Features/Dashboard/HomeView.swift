import SwiftUI

enum HomeSheet: Identifiable {
    case tile(String)

    var id: String {
        switch self {
        case .tile(let id): "tile:\(id)"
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
    @Environment(\.chosenTypeSize) private var typeSize
    @State private var sheet: HomeSheet?
    @State private var expanded: HomeSheet?
    /// `-tile <id>` opens a tile once the home has loaded, so it can tell a tile with a sheet from one that opens a tab.
    @State private var launchTile = UserDefaults.standard.string(forKey: "tile").flatMap { $0.isEmpty ? nil : $0 }
    @State private var width: CGFloat = 0
    @State private var height: CGFloat = 0
    @State private var safeTop: CGFloat = 0
    @State private var lock = ScrollLock()
    @State private var editor: DashboardEditor?
    @State private var scroll = DashboardScroll()
    /// The first run, which `-welcome YES` or a step's name shows over any home, for screenshots and UI tests.
    @State private var setup = ["YES", "name", "home", "appleHome", "away", "wall", "template"].contains(UserDefaults.standard.string(forKey: "welcome"))
    @State private var connecting = false
    @Namespace private var zoom
    @State private var openAction = StableAction<String>()
    @State private var editAction = StableAction<String>()

    /// An account that just signed in starts on its first run before its home loads, so the dashboard never shows first.
    private var welcoming: Bool { editor == nil && (setup || app.needsSetup && app.arrival != nil) }
    /// The first run covers the page unless the home failed to load, whose error shows instead.
    private var setupShown: Bool { welcoming && (store.snapshot != nil || store.loadError == nil) }
    private var unset: Bool { store.snapshot.map { $0.integrations.isEmpty && $0.cameras.isEmpty && tiles($0).isEmpty } == true }

    private var shownRoom: String? { chosenRoom.wrappedValue }
    /// The web's phone breakpoint: a narrow window, or any iPhone, which is a phone on its side too.
    private var phone: Bool { sizeClass == .compact || UIDevice.current.userInterfaceIdiom == .phone }
    private var screen: String { wall.settings.enabled ? "wall" : phone ? "phone" : "tablet" }
    private var padding: CGFloat { wall.settings.enabled ? WallCorner.inset : phone ? Space.margin(width) : width > 1100 ? Space.xxl : Space.xl }
    private var gridWidth: CGFloat { wall.settings.enabled || phone ? width - padding * 2 : min(1180, width - padding * 2) }
    /// A tablet takes its columns from the window's width, as the web does from the viewport.
    private var metrics: GridMetrics { GridMetrics(width: phone ? gridWidth : width) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    if !welcoming {
                        if wall.settings.enabled {
                            WallHeader(title: title, subtitle: subtitle, safeTop: safeTop) { HeaderStatus() }
                        } else {
                            HomeHeader(title: title, subtitle: subtitle) { HeaderStatus() } bar: { bar }
                        }
                    }
                    if setupShown {
                        EmptyView()
                    } else if let snapshot = store.snapshot {
                        let tiles = editor?.tiles ?? tiles(snapshot)
                        Group {
                            if let editor {
                                EditActions(editor: editor, done: wall.settings.enabled ? { finishEditing() } : nil)
                                PageBar(pages: snapshot.pages, current: editor.pageId) { id in switchPage(id) }.onBackground()
                            } else if !wall.settings.enabled, case let shown = rooms(snapshot), shown.count > 1 {
                                RoomBar(rooms: shown, selection: chosenRoom).onBackground()
                            }
                        }
                        .transition(.opacity.animation(Motion.fade))
                        if let error = editor?.error { Text(error).font(.footnote).foregroundStyle(.red) }
                        Group {
                            if tiles.isEmpty {
                                empty(snapshot)
                            } else if gridWidth > 0 {
                                DashboardGrid(tiles: tiles, snapshot: snapshot, metrics: metrics, placed: editor != nil || shownRoom == nil, editor: editor, phone: phone,
                                              hidden: TileConditions.hidden(tiles, in: snapshot, screen: screen))
                                    .dynamicTypeSize(typeSize)
                            }
                        }
                        .transition(Motion.arrive)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("dashboard")).minY } action: { old, new in hold(by: new - old) }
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
                .padding(.bottom, wall.settings.enabled ? WallCorner.inset : AskHearthButton.clearance + Space.l)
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
            .onScrollPhaseChange { _, phase in lock.scrolling = phase.isScrolling }
            .modifier(ScrollPositioned(scroll: scroll))
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in scroll.y = y }
            .scrollEdgeEffectHidden(welcoming, for: .bottom)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { width = $0.width; height = $0.height }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeTop = $0 }
            .overlay {
                if setupShown {
                    SetupView { withAnimation(Motion.reduced(.smooth(duration: 0.6))) { setup = false } }
                        .transition(.opacity)
                }
            }
            .background { if welcoming { OnboardingBackdrop() } else { Wallpaper(background: app.background, photo: app.photo) } }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .onChange(of: welcoming, initial: true) { _, value in homeWelcoming.wrappedValue = value }
            .onChange(of: store.snapshot != nil, initial: true) { _, loaded in
                guard loaded, app.needsSetup, app.arrival == nil else { return }
                if unset { setup = true } else { app.finishSetup() }
            }
            .connectionsSheet($connecting)
            // The tab bar leaves once the touch that started editing lifts: hiding it under a finger cancels the drag.
            .onChange(of: editor != nil && !lock.locked) { _, value in
                if value || editor == nil { withAnimation(Tiles.spring) { homeEditing.wrappedValue = value } }
            }
            .task(id: editor?.added) { await reveal(editor?.added) }
            .refreshes { await store.refresh(fresh: true) }
            .task(id: store.snapshot == nil) {
                startFromLaunch()
                guard store.snapshot != nil else { return }
                guard let id = launchTile else { return }
                launchTile = nil
                open(id)
            }
            .task(id: store.snapshot?.pages.map(\.id)) { await followSchedule() }
            .onChange(of: pageId) { chosenRoom.wrappedValue = nil }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .tile(let id): TileSheet(tileId: id, pageId: page?.id).environment(store)
                }
            }
            .fullScreenCover(item: $expanded) { expanded in
                if case .tile(let id) = expanded {
                    ThermostatScreen(tileId: id, pageId: page?.id)
                        .environment(store)
                        .environment(app)
                        .navigationTransition(.zoom(sourceID: id, in: zoom))
                }
            }
            .overlay {
                ZStack {
                    if sheet != nil, !phone { Color.black.opacity(0.2).ignoresSafeArea().allowsHitTesting(false).transition(.opacity) }
                }
                .animation(.easeOut(duration: 0.2), value: sheet != nil)
            }
            .sheet(item: Binding(get: { editor?.sheet }, set: { editor?.sheet = $0 })) { sheet in
                if let editor, let snapshot = store.snapshot {
                    switch sheet {
                    case .tile(let id): TileSettingsSheet(tileId: id, editor: editor, snapshot: snapshot, phone: phone)
                    case .add: AddTileSheet(editor: editor, snapshot: snapshot)
                    case .templates: TemplateSheet(editor: editor, snapshot: snapshot)
                    case .scene:
                        SceneEditor(scene: nil) { id in
                            withAnimation(Tiles.spring) { editor.add(.new(kind: "scene", link: "scene:\(id)", size: DashboardLayout.defaultSize("scene", adjustable: false))) }
                        }
                        .environment(store)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                ZStack {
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
        }
        .haptic(trigger: editor != nil) { _, editing in .impact(weight: editing ? .medium : .light) }
        .environment(\.openTile, openAction { open($0) })
        .environment(\.tileNamespace, zoom)
        .environment(\.scrollLock, lock)
        .environment(\.startEditing, editAction { _ in startEditing() })
    }

    /// Activity has nothing to control, so opening it goes to the Activity tab; a thermostat zooms full screen from its tile.
    private func open(_ tileId: String) {
        guard let snapshot = store.snapshot, let tile = tiles(snapshot).first(where: { $0.id == tileId }) else { return sheet = .tile(tileId) }
        if tile.kind == "activity" { showActivity(()) } else if snapshot.device(tile.link)?.kind == "thermostat" { expanded = .tile(tileId) } else { sheet = .tile(tileId) }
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
        guard scroll.y > 1, abs(change) > 0.5 else { return }
        let target = scroll.y + change
        Task { withAnimation(Tiles.spring) { scroll.position.scrollTo(y: target) } }
    }

    /// Scrolls a tile just added into view once its sheet has gone, then lets its outline fade.
    private func reveal(_ id: String?) async {
        guard let id else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        withAnimation(Tiles.spring) { scroll.position.scrollTo(id: id, anchor: .center) }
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

    /// The rooms of the devices with a tile on this page for this kind of screen, in the home's order.
    private func rooms(_ snapshot: HomeSnapshot) -> [String] {
        let tiles = DashboardLayout.resolve(page?.layout ?? [], devices: snapshot.devices).filter { $0.when?.screen.map { $0 == screen } ?? true }
        let present = Set(tiles.compactMap { snapshot.device($0.link)?.room })
        return snapshot.rooms.filter(present.contains)
    }

    private func tiles(_ snapshot: HomeSnapshot) -> [Tile] {
        let tiles = DashboardLayout.resolve(page?.layout ?? [], devices: snapshot.devices)
        guard let shownRoom else { return tiles }
        return tiles.filter { snapshot.device($0.link)?.room == shownRoom }
    }

    private var title: String {
        let words = Greeting.words()
        guard !wall.settings.enabled, let name = app.account?.firstName, !name.isEmpty else { return words }
        return "\(words), \(name)"
    }

    private var subtitle: String {
        let date = wall.settings.enabled ? WallClock.now.formatted(.dateTime.weekday(.wide).month(.wide).day()) : nil
        guard let devices = store.snapshot?.devices else { return date ?? "" }
        let lights = devices.filter { $0.kind == "light" && $0.isOn && HeaderLights.shared.counts($0) }.count
        var parts = [date, lights == 0 ? "All lights off" : "\(lights) \(lights == 1 ? "light" : "lights") on"].compactMap(\.self)
        if let current = devices.lazy.compactMap({ if case .thermostat(let e) = $0 { e.current } else { nil } }).first {
            parts.append("\(Temperature.format(current))° inside")
        }
        return parts.joined(separator: " · ")
    }

    /// Above the greeting: the page menu on the left and the options on the right, which Done replaces while editing.
    @ViewBuilder private var bar: some View {
        if let pages = store.snapshot?.pages {
            HStack {
                if editor == nil, let page {
                    PageMenu(pages: pages, current: page.id) { id in withAnimation(Tiles.spring) { pageId = id } }
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
                if editor != nil {
                    Button { finishEditing() } label: {
                        Text("Done").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, Space.s)
                            .frame(height: 32)
                            .glassEffect(.regular.interactive(), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                } else {
                    Menu {
                        Button("Edit Home Screen", systemImage: "pencil") { startEditing() }
                        Button("Wall Tablet Mode", systemImage: "ipad.landscape") { withAnimation(WallMotion.wake) { wall.settings.enabled = true } }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 32, height: 32)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .accessibilityLabel("Home options")
                    .transition(.opacity)
                }
            }
            .animation(Motion.fade, value: editor == nil)
        }
    }

    @ViewBuilder private func empty(_ snapshot: HomeSnapshot) -> some View {
        if shownRoom == nil, snapshot.integrations.isEmpty, snapshot.devices.isEmpty {
            VStack(alignment: .leading, spacing: Space.m) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("Bring your home in").font(.title3.weight(.medium)).accessibilityAddTraits(.isHeader)
                    Text("Connect Home Assistant or a Matter server, and its devices appear here.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Button("Open Connections") { Haptics.tap(); connecting = true }
                    .font(.subheadline.weight(.medium))
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .accessibilityIdentifier("emptyConnections")
            }
            .padding(Space.l)
            .frame(maxWidth: 460, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
            .frame(maxWidth: .infinity)
            .padding(.top, Space.xl)
        } else {
            ContentUnavailableView {
                Label(shownRoom == nil ? "Nothing on this page yet" : "Nothing in \(shownRoom ?? "")", systemImage: "square.grid.2x2")
            } description: {
                Text(shownRoom != nil ? "Add a tile for one of its devices, or give a device this room under Settings, Rooms." : "Tap ••• at the top and choose Edit Home Screen to add tiles, or start from a template.")
            }
            .padding(.top, 60)
        }
    }
}

/// Where the dashboard is scrolled, kept out of `HomeView`'s state: the offset changes every frame of a scroll and nothing
/// draws from it, and the position changes as tiles pass the top, which only `.scrollPosition` reads.
@MainActor
@Observable
private final class DashboardScroll {
    var position = ScrollPosition(idType: String.self)
    @ObservationIgnored var y: CGFloat = 0
}

private struct ScrollPositioned: ViewModifier {
    @Bindable var scroll: DashboardScroll

    func body(content: Content) -> some View { content.scrollPosition($scroll.position) }
}

/// The page's rooms as a row of glass chips, one tap away, as on the web dashboard. When they will not all fit, All stays and
/// the rest fold into one chip that opens a menu of them and names the room chosen.
struct RoomBar: View {
    let rooms: [String]
    @Binding var selection: String?
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 30
    @ScaledMetric(relativeTo: .footnote) private var padding: CGFloat = Space.s

    var body: some View {
        GlassEffectContainer(spacing: Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.xs) {
                    chip("All", nil)
                    ForEach(rooms, id: \.self) { chip($0, $0) }
                }
                HStack(spacing: Space.xs) {
                    chip("All", nil)
                    menu
                }
            }
            .padding(.vertical, Space.xxs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var menu: some View {
        Menu {
            Picker("Room", selection: Binding(get: { selection }, set: { room in Haptics.tick(); withAnimation(Tiles.spring) { selection = room } })) {
                ForEach(rooms, id: \.self) { Text($0).tag(Optional($0)) }
            }
        } label: {
            HStack(spacing: 5) {
                Text(selection ?? "Rooms")
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
            }
            .modifier(Chip(selected: selection != nil, height: height, padding: padding))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(selection.map { "Room, \($0)" } ?? "Rooms")
    }

    private func chip(_ title: String, _ value: String?) -> some View {
        let selected = selection == value
        return Button {
            Haptics.tick()
            withAnimation(Tiles.spring) { selection = value }
        } label: {
            Text(title).modifier(Chip(selected: selected, height: height, padding: padding))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private struct Chip: ViewModifier {
        let selected: Bool
        let height: CGFloat
        let padding: CGFloat

        func body(content: Content) -> some View {
            content
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                .padding(.horizontal, padding)
                .frame(height: height)
                .glassEffect(selected ? .regular.tint(Color.primary.opacity(0.88)).interactive() : .regular.tint(Color.primary.opacity(0.04)).interactive(), in: .capsule)
                .contentShape(.capsule)
        }
    }
}

/// What editing offers beside the page, as the web's header does: picking several tiles, a template, and adding a tile.
struct EditActions: View {
    let editor: DashboardEditor
    /// On a wall tablet, which hides the navigation bar, Done sits here instead.
    var done: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            actions(compact: false)
            actions(compact: true)
        }
        .padding(.vertical, Space.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actions(compact: Bool) -> some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if editor.selected != nil {
                    Button("Cancel") { withAnimation(Tiles.fade) { editor.selected = nil } }.buttonStyle(.glass)
                } else {
                    if !editor.tiles.isEmpty {
                        Button("Select", systemImage: "checklist") { withAnimation(Tiles.fade) { editor.selected = [] } }
                            .labelStyle(compact ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon)).buttonStyle(.glass)
                    }
                    Button("Templates", systemImage: "rectangle.3.group") { editor.sheet = .templates }
                        .labelStyle(compact ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon)).buttonStyle(.glass)
                    Button("Add tile", systemImage: "plus") { editor.sheet = .add }.buttonStyle(.glass)
                    Button("Add scene", systemImage: "movieclapper") { editor.sheet = .scene }.buttonStyle(.glass).accessibilityIdentifier("add-scene")
                }
                if let done { Button("Done", action: done).fontWeight(.semibold).buttonStyle(.glass) }
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .fixedSize()
        }
    }
}

private struct AnyLabelStyle: LabelStyle {
    private let make: (Configuration) -> AnyView
    init(_ style: some LabelStyle) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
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
