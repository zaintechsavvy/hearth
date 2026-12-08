import SwiftUI

struct PowerHistory: Codable, Sendable {
    struct Point: Codable, Sendable {
        var t: Double
        var v: Double
    }

    var points: [Point]

    /// Ports `lastRun`: the latest stretch above the threshold that lasted five minutes, or the one still going.
    func lastRun(_ threshold: Double) -> (start: Double, end: Double?)? {
        var index = points.count - 1
        while index >= 0 {
            while index >= 0, points[index].v <= threshold { index -= 1 }
            if index < 0 { return nil }
            let endIndex = index
            while index > 0, points[index - 1].v > threshold { index -= 1 }
            let start = points[index].t
            let end = endIndex == points.count - 1 ? nil : points[endIndex + 1].t
            if (end ?? points[endIndex].t) - start >= 300_000 || end == nil { return (start, end) }
            index -= 1
        }
        return nil
    }
}

/// Washers, dryers, and dishwashers: running and for how long, and "done, empty it" until someone does.
struct AppliancesTile: View {
    let tile: Tile
    let appliances: [(item: WidgetItem, data: Appliance)]

    var body: some View {
        if appliances.isEmpty {
            SetupTile(tile: tile, symbol: "washer", title: "Watch the laundry", hint: "Pick a washer or dryer's power plug", tone: "#3b82f6")
        } else {
            let wide = tile.size == TileSize(4, 1)
            VStack(alignment: .leading, spacing: 8) {
                if tile.size.rows > 1 { Text(tile.label ?? "Laundry and dishes").font(.subheadline.weight(.semibold)) }
                let layout = wide ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                layout {
                    ForEach(appliances.prefix(tile.size.rows == 1 ? (wide ? 2 : 1) : 3), id: \.item.id) { ApplianceRow(item: $0.item, appliance: $0.data) }
                }
                if tile.size.rows > 1 { Spacer(minLength: 0) }
            }
            .padding(tile.size.rows == 1 ? 12 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: tile.size.rows == 1 ? .leading : .topLeading)
            .householdSurface(tile)
        }
    }
}

struct ApplianceRow: View {
    let item: WidgetItem
    let appliance: Appliance
    @Environment(HomeStore.self) private var store
    @State private var history: PowerHistory?

    private static let noun = ["washer": "washing", "dryer": "drying", "dishwasher": "dishes", "other": "cycle"]
    private static let symbol = ["washer": "washer", "dryer": "dryer", "dishwasher": "dishwasher", "other": "powerplug"]

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date.timeIntervalSince1970 * 1000
            let sensor = store.snapshot?.device(appliance.sensorId)
            let reading: Double? = if case .sensor(let e)? = sensor { e.value } else { nil }
            let points = (history?.points ?? []) + (reading.map { [PowerHistory.Point(t: now, v: $0)] } ?? [])
            let run = PowerHistory(points: points).lastRun(appliance.threshold)
            let running = (reading ?? 0) > appliance.threshold
            let emptied = appliance.emptiedAt.flatMap(ISO8601.parse).map { $0.timeIntervalSince1970 * 1000 } ?? 0
            let done = !running ? run?.end.flatMap { $0 > emptied && now - $0 < 12 * 3_600_000 ? $0 : nil } : nil
            let words = sensor == nil ? "Its power sensor is gone" : running ? "Running" + (run.map { " · \(Self.minutes(now - $0.start))" } ?? "") : done.map { "Done \(Self.minutes(now - $0)) ago" } ?? "Idle"
            HStack(spacing: 10) {
                Image(systemName: Self.symbol[appliance.type] ?? "washer").font(.system(size: 16, weight: .medium))
                    .foregroundStyle(running ? .white : done != nil ? Color(hex: "#22c55e") : .secondary)
                    .symbolEffect(.wiggle, options: .repeat(.periodic(delay: 2)), isActive: running)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(running ? Color(hex: "#3b82f6") : done != nil ? Color(hex: "#22c55e").opacity(0.16) : Color.primary.opacity(0.07)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(appliance.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(words).font(.caption).foregroundStyle(done != nil ? Color(hex: "#16a34a") : .secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if done != nil {
                    Button {
                        Haptics.success()
                        var next = appliance
                        next.emptiedAt = ISO8601.string(Date())
                        Task { try? await store.perform("saveWidgetItem", "appliance", JSONValue(next), .string(item.id)) }
                    } label: {
                        ViewThatFits {
                            Label("Emptied", systemImage: "checkmark")
                            Image(systemName: "checkmark")
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                        .accessibilityLabel("Emptied the \(Self.noun[appliance.type] ?? "cycle")")
                }
            }
        }
        .task(id: appliance.sensorId) { await load() }
        .onChange(of: store.changes) { Task { await load() } }
    }

    private func load() async {
        let id = appliance.sensorId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? appliance.sensorId
        history = try? await store.fetch("/api/devices/\(id)/history?range=24h") { $0.powerHistory(appliance.sensorId) }
    }

    static func minutes(_ ms: Double) -> String {
        let total = max(1, Int((ms / 60_000).rounded()))
        return total < 60 ? "\(total) min" : "\(total / 60) h" + (total % 60 > 0 ? " \(total % 60) min" : "")
    }
}

struct AppliancesEditor: View {
    let appliances: [(item: WidgetItem, data: Appliance)]
    @Environment(HomeStore.self) private var store

    private static let types = [("washer", "Washer"), ("dryer", "Dryer"), ("dishwasher", "Dishwasher"), ("other", "Something else")]

    var body: some View {
        let sensors: [Entity<Sensor>] = (store.snapshot?.devices ?? []).compactMap { if case .sensor(let e) = $0, e.sensorClass == "power" { e } else { nil } }
        ItemCollection(kind: "appliance", items: appliances, addLabel: "Add an appliance") {
            Appliance(name: "Washer", type: "washer", sensorId: sensors.first { $0.name.range(of: "wash|dry|dish", options: [.regularExpression, .caseInsensitive]) != nil }?.id ?? sensors.first?.id ?? "", threshold: 5, emptiedAt: nil)
        } describe: { appliance in
            ItemSummary(title: appliance.name, detail: "\(Self.types.first { $0.0 == appliance.type }?.1 ?? "Appliance") · runs above \(Temperature.format(appliance.threshold)) W", color: "#3b82f6", symbol: "washer")
        } fields: { $appliance in
            InputField(label: "Name", text: $appliance.name, limit: 30)
            FieldBox(label: "It is a") {
                Picker("It is a", selection: Binding { appliance.type } set: { type in
                    if appliance.name == Self.types.first(where: { $0.0 == appliance.type })?.1 { appliance.name = Self.types.first { $0.0 == type }?.1 ?? appliance.name }
                    appliance.type = type
                }) { ForEach(Self.types, id: \.0) { Text($0.1).tag($0.0) } }
                    .pickerStyle(.segmented)
            }
            if sensors.isEmpty {
                Text("No power sensors yet. Plug it into a smart plug that measures power, and it shows up here.").font(.footnote).foregroundStyle(.secondary)
            } else {
                HStack {
                    Text("Power sensor").font(.subheadline)
                    Spacer()
                    Picker("Power sensor", selection: $appliance.sensorId) {
                        ForEach(sensors, id: \.id) { sensor in Text(sensor.room.map { "\(sensor.name) · \($0)" } ?? sensor.name).tag(sensor.id) }
                    }
                }
            }
            FieldBox(label: "Running above (watts)") {
                Stepper("\(Temperature.format(appliance.threshold)) W", value: $appliance.threshold, in: 1...500).font(.subheadline.monospacedDigit())
                Text("Most machines idle under 5 W.").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
