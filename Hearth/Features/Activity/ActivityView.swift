import SwiftUI

/// Everything that happened at home, newest first, a day to a glass panel, filtered by kind and room as on the web. A line
/// that stands for several changes opens to show each, and a device can be muted out of it.
struct ActivityView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var entries: [ActivityEntry] = []
    @State private var more = false
    @State private var next: String?
    @State private var loading = false
    @State private var error: String?
    @State private var loaded = false
    @State private var category = UserDefaults.standard.string(forKey: "activityCategory")
    @State private var room: String?
    @State private var opened: Set<String> = []
    @State private var muted: [Device] = []
    @State private var undo: (ids: [String], name: String, quiet: Bool)?
    @State private var shownFilter: String?

    private static let filters: [(String?, String)] = [(nil, "All"), ("doors", "Doors and locks"), ("lights", "Lights"), ("sensors", "Sensors"), ("climate", "Climate"), ("automations", "Automations"), ("system", "System")]

    private var days: [(day: Date, entries: [ActivityEntry])] {
        let calendar = Calendar.current
        return Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top) {
                        PageHeader(title: "Activity", subtitle: "What happened at home, and who did it")
                        if !muted.isEmpty { mutedMenu.onBackground() }
                    }
                    filters.onBackground()
                    if let error, entries.isEmpty {
                        ContentUnavailableView("Activity is unavailable", systemImage: "clock.badge.exclamationmark", description: Text(error)).padding(.top, 80)
                    } else if loaded && entries.isEmpty {
                        ContentUnavailableView("Nothing yet", systemImage: "clock", description: Text("Unlock a door, switch a light, or open the garage, and it shows up here.")).padding(.top, 80)
                    }
                    ForEach(days, id: \.day) { day in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(label(day.day)).font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.leading, 4).onBackground()
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(day.entries) { entry in row(entry) }
                            }
                            .padding(16)
                            .glassEffect(.regular, in: .rect(cornerRadius: Tiles.radius))
                        }
                    }
                    if more {
                        Button(loading ? "Loading" : "Show earlier") { Task { await load(more: true) } }
                            .buttonStyle(.glass)
                            .frame(maxWidth: .infinity)
                            .disabled(loading)
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .background { Wallpaper(background: app.background, photo: app.photo) }
            .navigationTitle("Activity")
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await load(more: false) }
            .task(id: "\(store.changes)|\(category ?? "")|\(room ?? "")") { await load(more: false) }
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
                        let button = Button(title) { Haptics.tick(); category = value }.font(.subheadline.weight(.medium))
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

    private var mutedMenu: some View {
        Menu {
            ForEach(muted) { device in
                Button("Show \(device.name) again", systemImage: "bell") { quiet([device.id], name: device.name, false) }
            }
        } label: {
            Label("Muted: \(muted[0].name)\(muted.count > 1 ? " +\(muted.count - 1)" : "")", systemImage: "bell.slash")
                .font(.footnote.weight(.medium))
        }
        .buttonStyle(.glass)
        .padding(.top, 8)
    }

    @ViewBuilder private func row(_ entry: ActivityEntry) -> some View {
        let device = store.snapshot?.device(entry.deviceId)
        VStack(alignment: .leading, spacing: 10) {
            if let group = entry.group, !group.isEmpty {
                Button {
                    withAnimation(Tiles.spring) { if !opened.insert(entry.id).inserted { opened.remove(entry.id) } }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        ActivityRow(entry: entry, device: device)
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(opened.contains(entry.id) ? 180 : 0))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint(opened.contains(entry.id) ? "Hides each change" : "Shows each change")
                if opened.contains(entry.id) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(group) { step in
                            HStack(spacing: 10) {
                                Circle().fill(step.lit ? Color.litBottom : Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                                Text(step.what).font(.footnote)
                                Spacer()
                                Text(step.date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                    .padding(.leading, 44)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            } else {
                ActivityRow(entry: entry, device: device)
            }
        }
        .contextMenu {
            if device != nil {
                Button("Mute \(entry.name) in Activity", systemImage: "bell.slash") { quiet(entry.deviceIds ?? [entry.deviceId ?? ""], name: entry.name, true) }
            }
        }
    }

    private func quiet(_ ids: [String], name: String, _ on: Bool, offer: Bool = true) {
        Haptics.tap()
        Task {
            do {
                try await store.setQuiet(ids, on)
                withAnimation(Tiles.spring) { undo = offer ? (ids, name, on) : nil }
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

    private func load(more earlier: Bool) async {
        guard !loading else { return }
        loading = true
        defer { loading = false; loaded = true }
        muted = store.muted
        do {
            let page = try await store.activity(before: earlier ? next ?? entries.last?.at : nil, category: category, room: room)
            withAnimation(Tiles.spring) {
                if earlier {
                    let known = Set(entries.map(\.id))
                    entries += page.entries.filter { !known.contains($0.id) }
                } else {
                    let filter = "\(category ?? "")|\(room ?? "")", fresh = Set(page.entries.map(\.id))
                    let older = shownFilter == filter ? entries.filter { !fresh.contains($0.id) && $0.at < (page.entries.last?.at ?? "") } : []
                    entries = page.entries + older
                    shownFilter = filter
                }
            }
            if earlier || next == nil || entries.count == page.entries.count { more = page.more; next = page.next ?? page.entries.last?.at }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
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
