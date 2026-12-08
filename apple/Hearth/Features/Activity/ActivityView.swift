import SwiftUI

/// Everything that happened at home, newest first, a day to a glass panel, a page at a time.
struct ActivityView: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var entries: [ActivityEntry] = []
    @State private var more = false
    @State private var next: String?
    @State private var loading = false
    @State private var error: String?
    @State private var loaded = false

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
                    PageHeader(title: "Activity", subtitle: "What changed at home, and who changed it")
                    if let error, entries.isEmpty {
                        ContentUnavailableView("Activity is unavailable", systemImage: "clock.badge.exclamationmark", description: Text(error)).padding(.top, 80)
                    } else if loaded && entries.isEmpty {
                        ContentUnavailableView("Nothing yet", systemImage: "clock", description: Text("Changes at home show here, with who made them.")).padding(.top, 80)
                    }
                    ForEach(days, id: \.day) { day in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(label(day.day)).font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.leading, 4).onBackground()
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(day.entries) { ActivityRow(entry: $0, device: store.snapshot?.device($0.deviceId)) }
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
            .task(id: store.changes) { await load(more: false) }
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
        do {
            let page = try await store.activity(before: earlier ? next ?? entries.last?.at : nil)
            withAnimation(Tiles.spring) {
                if earlier {
                    let known = Set(entries.map(\.id))
                    entries += page.entries.filter { !known.contains($0.id) }
                } else {
                    let fresh = Set(page.entries.map(\.id))
                    let older = entries.filter { !fresh.contains($0.id) && $0.at < (page.entries.last?.at ?? "") }
                    entries = page.entries + older
                }
            }
            if earlier || next == nil { more = page.more; next = page.next ?? page.entries.last?.at }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
