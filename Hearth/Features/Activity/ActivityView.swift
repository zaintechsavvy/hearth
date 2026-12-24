import SwiftUI

/// Everything that happened at home, newest first, a day to a panel, filtered by kind and room as on the web. A line
/// that stands for several changes, or for several devices changing together, opens to show each with its time.
/// Tapping a line, or its menu, offers to mute its device, and the Muted button lists what is muted.
struct ActivityView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @State private var entries: [ActivityEntry] = []
    @State private var more = false
    @State private var next: String?
    @State private var loading = false
    @State private var reads = 0
    @State private var safeTop: CGFloat = 0
    @State private var error: String?
    @State private var loaded = false
    @State private var category = UserDefaults.standard.string(forKey: "activityCategory")
    @State private var room: String?
    @State private var opened: Set<String> = []
    @State private var muted: [Device] = []
    @State private var undo: (ids: [String], name: String, quiet: Bool)?
    @State private var shownFilter: String?
    @State private var muting: String?
    @State private var showsMuted = false

    private static let filters: [(String?, String)] = [(nil, "All"), ("doors", "Doors and locks"), ("lights", "Lights"), ("sensors", "Sensors"), ("climate", "Climate"), ("automations", "Automations"), ("system", "System")]

    /// Each day's lines, with changes sent from here shown before the server tells of them, each under its tile's name.
    private func days(_ tiles: ActivityTiles) -> [(day: Date, entries: [ActivityEntry])] {
        let calendar = Calendar.current
        let sent = store.withSent(entries, tiles: tiles, by: app.account?.firstName).filter { line in
            !line.id.hasPrefix("sent:") || ((category ?? line.category) == line.category && (room ?? line.room) == line.room)
        }
        return Dictionary(grouping: ActivityGrouping.group(sent).map(tiles.named)) { calendar.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        let tiles = ActivityTiles(store.snapshot, homeKit: store.homeKit)
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    HStack(alignment: .center) {
                        PageHeader(title: "Activity", subtitle: "")
                        if !muted.isEmpty, !wall.settings.enabled { mutedMenu(size: 32).onBackground().padding(.top, 4) }
                    }
                    // Level with the wall tablet's corner buttons, less the header's own 4 points above its title.
                    .padding(.top, wall.settings.enabled ? max(0, WallCorner.inset - 4 - safeTop) : 0)
                    filters.onBackground()
                    if let error, entries.isEmpty {
                        ContentUnavailableView {
                            Label("Couldn’t load activity", systemImage: "clock")
                        } description: {
                            Text(error)
                        } actions: {
                            Button("Retry") { retry() }.buttonStyle(.glass)
                        }
                        .padding(.top, Space.xxl)
                            .onBackground()
                            .transition(Motion.arrive)
                    } else if loaded && entries.isEmpty && store.sentLines.isEmpty {
                        ContentUnavailableView("Nothing yet", systemImage: "clock", description: Text("Unlock a door, switch a light, or open the garage, and it shows up here."))
                            .padding(.top, Space.xxl)
                            .onBackground()
                            .transition(Motion.arrive)
                    } else if !loaded {
                        SkeletonRows().padding(.horizontal, Space.m).padding(.vertical, Space.xxs).background { DayPanel() }.transition(.opacity)
                    }
                    ForEach(days(tiles), id: \.day) { day in
                        VStack(alignment: .leading, spacing: Space.xs) {
                            Text(label(day.day))
                                .font(.title3.weight(.medium))
                                .padding(.horizontal, Space.xxs)
                                .onBackground()
                                .accessibilityAddTraits(.isHeader)
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(day.entries) { entry in
                                    if entry.id != day.entries.first?.id { Divider().padding(.leading, 32) }
                                    row(entry, tiles: tiles).transition(.opacity)
                                }
                            }
                            .padding(.horizontal, Space.m)
                            .padding(.vertical, Space.xxs)
                            .background { DayPanel() }
                        }
                        .transition(Motion.arrive)
                    }
                    if more {
                        Button(loading ? "Loading" : "Show earlier") { Task { await load(more: true) } }
                            .buttonStyle(.glass)
                            .frame(maxWidth: .infinity)
                            .disabled(loading)
                    }
                }
                .frame(maxWidth: 720)
                .padding(.horizontal, Space.m)
                .padding(.bottom, UIDevice.current.userInterfaceIdiom == .pad ? AskHearthButton.clearance : Space.xl)
                .frame(maxWidth: .infinity)
            }
            .overlay(alignment: .topTrailing) {
                // Beside the wall tablet's corner buttons, at their size and height, rather than at the column's edge.
                if !muted.isEmpty, wall.settings.enabled {
                    mutedMenu(size: WallCorner.size)
                        .padding(.top, max(0, WallCorner.inset - safeTop))
                        .padding(.trailing, WallCorner.inset + WallCorner.width + WallCorner.gap)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeTop = $0 }
            .background { Wallpaper(background: app.background, photo: app.photo, blur: 48) }
            .navigationTitle("Activity")
            .toolbar(.hidden, for: .navigationBar)
            .refreshes { await load(more: false) }
            .onAppear {
                // Opens on the page the store last read, which the Activity tile shows too, and reads it again behind.
                guard !loaded, category == nil, room == nil, let recent = store.recentActivity else { return }
                entries = recent
                shownFilter = "|"
                loaded = true
            }
            .task(id: "\(store.activityVersion)|\(category ?? "")|\(room ?? "")") { await load(more: false) }
            .safeAreaInset(edge: .bottom) {
                if let undo {
                    UndoBar(label: "\(undo.name) \(undo.quiet ? "muted" : "shown again")") { quiet(undo.ids, name: undo.name, !undo.quiet, offer: false) }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(Tiles.spring, value: undo?.name)
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Self.filters, id: \.1) { value, title in
                        let button = Button(title) { Haptics.tick(); withAnimation(Motion.snappy) { category = value } }.font(.subheadline.weight(.medium))
                        if category == value {
                            button.buttonStyle(.glassProminent).tint(Color(uiColor: .label)).foregroundStyle(Color(uiColor: .systemBackground))
                        } else {
                            button.buttonStyle(.glass)
                        }
                    }
                    if let rooms = store.snapshot?.rooms, !rooms.isEmpty {
                        Menu {
                            Picker("Room", selection: $room) {
                                Text("Every room").tag(String?.none)
                                ForEach(rooms, id: \.self) { Text($0).tag(Optional($0)) }
                            }
                        } label: {
                            Label(room ?? "Every room", systemImage: "chevron.down").labelStyle(TrailingIcon())
                        }
                        .font(.subheadline.weight(.medium))
                        .buttonStyle(.glass)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollClipDisabled()
    }

    private func mutedMenu(size: CGFloat) -> some View {
        Button { showsMuted = true } label: {
            Image(systemName: "bell.slash")
                .font(size > 32 ? .body : .subheadline.weight(.semibold))
                .frame(width: size, height: size)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Muted")
        .accessibilityValue(muted.map(\.name).joined(separator: ", "))
        .popover(isPresented: $showsMuted) {
            MutedList(devices: muted) { quiet([$0.id], name: $0.name, false) }
        }
    }

    private func row(_ entry: ActivityEntry, tiles: ActivityTiles) -> some View {
        let device = tiles.device(entry)
        let group = entry.group ?? []
        let members = group.isEmpty ? entry.members ?? [] : []
        let opens = !group.isEmpty || members.count > 1
        let open = opened.contains(entry.id)
        let ids = entry.deviceIds ?? device.map { [$0.id] } ?? []
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                if opens {
                    Haptics.tick()
                    withAnimation(Motion.gentle) { if !opened.insert(entry.id).inserted { opened.remove(entry.id) } }
                } else if device != nil {
                    Haptics.tick()
                    muting = entry.id
                }
            } label: {
                ActivityRow(entry: entry, device: tiles.device(entry), tileIcon: tiles.icon(entry), expanded: opens ? open : nil).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(opens ? (open ? "Hides each change" : "Shows each change") : device != nil ? "Shows ways to mute it" : "")
            .contextMenu {
                if device != nil {
                    Button("Mute in Activity", systemImage: "bell.slash") { quiet(ids, name: entry.name, true) }
                }
            }
            if open {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(group) { step in
                        stepLine(step.what, at: step.date, lit: step.lit)
                    }
                    ForEach(members, id: \.self) { member in
                        stepLine(member.name, at: member.date, lit: entry.lit)
                    }
                    if device != nil {
                        Button("Mute \(entry.name)", systemImage: "bell.slash") { Haptics.tick(); muting = entry.id }
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                            .buttonStyle(.plain)
                            .padding(.top, 2)
                    }
                }
                .padding(.leading, 32)
                .padding(.bottom, Space.xxs)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 10)
        .popover(isPresented: Binding { muting == entry.id } set: { if !$0 { muting = nil } }) {
            MuteOptions(entry: entry, device: device, symbol: ActivityRow.symbol(entry, device: tiles.device(entry), tileIcon: tiles.icon(entry))) {
                muting = nil
                quiet(ids, name: entry.name, true)
            }
        }
    }

    private func stepLine(_ text: String, at date: Date, lit: Bool) -> some View {
        HStack(spacing: 8) {
            Circle().fill(lit ? Color.activityLit : Color.secondary.opacity(0.6)).frame(width: 6, height: 6)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private func quiet(_ ids: [String], name: String, _ on: Bool, offer: Bool = true) {
        Haptics.tap()
        Task {
            do {
                try await store.setQuiet(ids, on)
                withAnimation(Motion.gentle) {
                    let tiles = ActivityTiles(store.snapshot, homeKit: store.homeKit)
                    if on { entries.removeAll { ids.contains($0.deviceId ?? "") || ids.contains(tiles.device($0)?.id ?? "") } }
                    muted = store.muted
                    if muted.isEmpty { showsMuted = false }
                    undo = offer ? (ids, name, on) : nil
                }
                if offer {
                    try? await Task.sleep(for: .seconds(6))
                    if undo?.ids == ids { withAnimation(Tiles.spring) { undo = nil } }
                }
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }

    private func label(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    /// A reload always runs, and only the newest one's page is shown, so a change made while an earlier read is still out
    /// is never dropped behind it. Earlier pages load one at a time.
    private func load(more earlier: Bool) async {
        if earlier {
            guard !loading else { return }
            loading = true
        } else {
            reads += 1
        }
        let read = reads
        var current: Bool { earlier || read == reads }
        defer {
            if earlier { loading = false }
            if current { loaded = true }
        }
        muted = store.muted
        let deadline = ContinuousClock.now + .seconds(10)
        do {
            var attempt: ActivityPage?
            while attempt == nil {
                do {
                    attempt = try await fetch(before: earlier ? next ?? entries.last?.at : nil, within: deadline - .now)
                } catch where !earlier && current && entries.isEmpty && !Task.isCancelled && ContinuousClock.now + .seconds(1) < deadline {
                    try await Task.sleep(for: .seconds(1))
                }
            }
            guard let page = attempt, current else { return }
            withAnimation(loaded ? Tiles.spring : nil) {
                if earlier {
                    let known = Set(entries.map(\.id))
                    entries += page.entries.filter { !known.contains($0.id) }
                } else {
                    let filter = "\(category ?? "")|\(room ?? "")", fresh = Set(page.entries.map(\.id))
                    let older = shownFilter == filter ? entries.filter { !fresh.contains($0.id) && $0.at < (page.entries.last?.at ?? "") }.map(named) : []
                    entries = page.entries + older
                    shownFilter = filter
                }
            }
            if earlier || next == nil || entries.count == page.entries.count { more = page.more; next = page.next ?? page.entries.last?.at }
            error = nil
        } catch {
            if !Task.isCancelled, current { self.error = error.localizedDescription }
        }
    }

    /// An earlier line kept across a reload, under its device's name now, as the server names the lines it sends.
    private func named(_ entry: ActivityEntry) -> ActivityEntry {
        guard entry.deviceIds == nil, let name = store.snapshot?.device(entry.deviceId)?.name, name != entry.name else { return entry }
        var entry = entry
        entry.name = name
        entry.group = entry.group?.map(named)
        return entry
    }

    private func fetch(before: String?, within limit: Duration) async throws -> ActivityPage {
        let (store, category, room) = (store, category, room)
        return try await withThrowingTaskGroup(of: ActivityPage.self) { group in
            group.addTask {
                // The first page of everything is the store's, which the Activity tile shows too.
                if before == nil, category == nil, room == nil { return try await store.loadRecentActivity() }
                return try await store.activity(before: before, category: category, room: room)
            }
            group.addTask { try await Task.sleep(for: limit); throw URLError(.timedOut) }
            defer { group.cancelAll() }
            guard let page = try await group.next() else { throw CancellationError() }
            return page
        }
    }

    private func retry() {
        Haptics.tap()
        withAnimation(Motion.fade) { error = nil; loaded = false }
        Task { await load(more: false) }
    }
}

/// A day's frosted panel, thinner than the app's so more of the wallpaper shows through.
private struct DayPanel: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = Radius.card()
        shape.fill(.thinMaterial).overlay(shape.fill(Color.white.opacity(scheme == .light ? 0.3 : 0)))
    }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon.font(.caption2.weight(.semibold))
        }
    }
}
