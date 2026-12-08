import SwiftUI

/// The next two weeks from the calendars added in Settings, grouped by day.
struct CalendarTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var agenda: Agenda?
    @State private var error: String?

    var body: some View {
        Group {
            if let agenda, agenda.calendars.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "calendar.badge.plus").font(.title3)
                    Text("Connect a calendar").font(.subheadline.weight(.medium))
                    Text("Google Calendar or any iCal address").font(.caption).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .padding()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    TimelineView(.everyMinute) { context in
                        HStack(alignment: .firstTextBaseline) {
                            Text(context.date.formatted(.dateTime.weekday(.wide))).font(.caption.weight(.medium)).foregroundStyle(Color.tile("rose"))
                            Spacer()
                            Text(context.date.formatted(.dateTime.month(.abbreviated).day())).font(.title3.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    if let agenda {
                        ScrollView { AgendaList(agenda: agenda, compact: true) }
                            .scrollDisabled(true)
                            .mask(LinearGradient(stops: [.init(color: .black, location: 0.85), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    } else if let error {
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .clipped()
        .tileSurface(.rest)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .task(id: tile.options.calendars) {
            while !Task.isCancelled {
                do { agenda = try await AgendaList.load(store, tile); error = nil } catch { if agenda == nil { self.error = "Your calendar is unavailable." } }
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }
}

struct CalendarSheet: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @State private var agenda: Agenda?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let agenda {
                if agenda.calendars.isEmpty {
                    ContentUnavailableView("No calendars yet", systemImage: "calendar.badge.plus", description: Text("Add Google Calendar or any iCal address in Hearth's settings on the web."))
                } else {
                    HStack(spacing: 8) {
                        ForEach(agenda.calendars.filter { tile.options.calendars?.contains($0.id) ?? true }, id: \.id) { calendar in
                            Label(calendar.name, systemImage: "circle.fill")
                                .font(.caption.weight(.medium))
                                .labelStyle(CalendarDot(color: Color.tile(calendar.color)))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .glassEffect(.regular, in: .capsule)
                        }
                    }
                    AgendaList(agenda: agenda, compact: false)
                }
            } else if let error {
                Text(error).foregroundStyle(.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(40)
            }
        }
        .padding(.top, 8)
        .task { do { agenda = try await AgendaList.load(store, tile) } catch { self.error = "Your calendar is unavailable." } }
    }
}

private struct CalendarDot: LabelStyle {
    var color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            configuration.title
        }
    }
}

struct AgendaList: View {
    let agenda: Agenda
    let compact: Bool

    static func load(_ store: HomeStore, _ tile: Tile) async throws -> Agenda {
        let ids = tile.options.calendars?.joined(separator: ",")
        return try await store.fetch("/api/calendar\(ids.map { "?ids=\($0)" } ?? "")") { home in DemoHome.agenda(home) }
    }

    private var days: [(String, [CalendarEvent])] {
        Dictionary(grouping: agenda.events) { $0.allDay ? String($0.start.prefix(10)) : ISO8601.parse($0.start).map(LocalDay.key) ?? $0.start }
            .map { ($0.key, $0.value.sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }) }
            .sorted { $0.0 < $1.0 }
    }

    var body: some View {
        let colors = Dictionary(agenda.calendars.map { ($0.id, $0.color) }, uniquingKeysWith: { first, _ in first })
        VStack(alignment: .leading, spacing: compact ? 12 : 20) {
            if !agenda.errors.isEmpty {
                Text(agenda.errors.count == agenda.calendars.count ? agenda.errors[0].message : "One calendar could not be read.").font(.caption).foregroundStyle(.secondary)
            }
            if agenda.events.isEmpty {
                Text("Nothing in the next two weeks.").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 12)
            }
            ForEach(days, id: \.0) { key, events in
                VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                    Text(Self.label(key)).font(compact ? .caption.weight(.medium) : .subheadline.weight(.medium)).foregroundStyle(.secondary)
                    ForEach(events) { event in
                        HStack(alignment: .top, spacing: 10) {
                            RoundedRectangle(cornerRadius: 2).fill(Color.tile(colors[event.calendarId])).frame(width: 3)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(event.title).font(compact ? .footnote.weight(.medium) : .body.weight(.medium)).lineLimit(compact ? 1 : 3)
                                Text([Self.time(event), event.location].compactMap(\.self).joined(separator: " · "))
                                    .font(compact ? .caption2 : .caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(compact ? 0 : 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background { if !compact { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.05)) } }
                    }
                }
            }
        }
    }

    static func label(_ key: String) -> String {
        let now = Date()
        if key == LocalDay.key(now) { return "Today" }
        if key == LocalDay.key(now.addingTimeInterval(86_400)) { return "Tomorrow" }
        return LocalDay.date(key)?.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) ?? key
    }

    static func time(_ event: CalendarEvent) -> String {
        guard !event.allDay, let start = ISO8601.parse(event.start) else { return "All day" }
        let end = ISO8601.parse(event.end)
        return end.map { "\(start.formatted(date: .omitted, time: .shortened)) – \($0.formatted(date: .omitted, time: .shortened))" } ?? start.formatted(date: .omitted, time: .shortened)
    }
}
