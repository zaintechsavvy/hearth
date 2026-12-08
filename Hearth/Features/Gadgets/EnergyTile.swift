import SwiftUI

/// The meters an energy tile reads, as `pickMeters` chooses them: the whole home's power and energy total, and every other power sensor, biggest first.
struct EnergyMeters {
    var main: Entity<Sensor>?
    var total: Entity<Sensor>?
    var parts: [Entity<Sensor>]

    private static func wholeHome(_ sensor: Entity<Sensor>) -> Bool {
        sensor.name.range(of: #"\b(home|house|total|whole|grid|main|mains|consumption)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    init(_ devices: [Device]) {
        let sensors = devices.compactMap { if case .sensor(let e) = $0, e.available, e.value != nil { e } else { nil } }
        let power = sensors.filter { $0.sensorClass == "power" }
        let energy = sensors.filter { $0.sensorClass == "energy" }
        let main = power.first(where: Self.wholeHome)
        self.main = main
        total = energy.first(where: Self.wholeHome) ?? energy.max { ($0.value ?? 0) < ($1.value ?? 0) }
        parts = power.filter { $0.id != main?.id }.sorted { ($0.value ?? 0) > ($1.value ?? 0) }
    }

    var isEmpty: Bool { main == nil && total == nil && parts.isEmpty }
    var now: Double { main?.value ?? parts.reduce(0) { $0 + ($1.value ?? 0) } }

    func today(_ points: [HistoryPoint]) -> Double? {
        guard let total, let value = total.value else { return nil }
        let midnight = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 * 1000
        guard let start = points.first(where: { $0.t >= midnight }) else { return nil }
        let used = total.unit == "Wh" ? (value - start.v) / 1000 : value - start.v
        return used >= 0 ? used : nil
    }

    static func shortName(_ sensor: Entity<Sensor>) -> String {
        let name = sensor.name.replacingOccurrences(of: #"\s*(power|consumption|watts?)$"#, with: "", options: [.regularExpression, .caseInsensitive])
        return name.isEmpty ? sensor.name : name
    }
}

/// Power right now, today's use and what it cost, and which devices are drawing the most.
struct EnergyTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var energy: DeviceHistory?
    @State private var power: DeviceHistory?

    var body: some View {
        let meters = EnergyMeters(store.snapshot?.devices ?? [])
        Group {
            if meters.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "bolt").font(.title2).foregroundStyle(.secondary)
                    Text("No energy readings yet").font(.subheadline.weight(.medium))
                    Text("Add a smart plug or energy monitor to Home Assistant and its power and energy sensors show up here.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(16)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    EnergyFigures(meters: meters, today: meters.today(energy?.points ?? []), price: tile.options.price)
                    if tile.size.columns >= 4, let power, power.points.count > 1 {
                        HistoryChart(history: power, tint: .tile("amber"), axis: false, format: Reading.watts).frame(height: 70)
                    }
                    EnergyBars(parts: Array(meters.parts.prefix(tile.size.columns >= 4 ? 4 : 3)))
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            }
        }
        .tileSurface(.rest)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .accessibilityElement(children: .combine)
        .task(id: store.changes) {
            if let total = meters.total, let next = try? await store.history(.sensor(total)) { energy = next }
            if tile.size.columns >= 4, let main = meters.main, let next = try? await store.history(.sensor(main)) { power = next }
        }
    }
}

struct EnergyFigures: View {
    let meters: EnergyMeters
    let today: Double?
    let price: Double?
    var large = false

    var body: some View {
        HStack(alignment: .top, spacing: large ? 32 : 20) {
            figure("Now", Reading.watts(meters.now), nil)
            if let today { figure("Today", String(format: "%.1f kWh", today), price.map { String(format: "about $%.2f", today * $0) }) }
            Spacer(minLength: 0)
        }
    }

    private func figure(_ label: String, _ value: String, _ note: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(large ? .largeTitle.weight(.medium) : .title2.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

struct EnergyBars: View {
    let parts: [Entity<Sensor>]

    var body: some View {
        let biggest = max(1, parts.map { $0.value ?? 0 }.max() ?? 1)
        VStack(spacing: 7) {
            ForEach(parts, id: \.base.id) { part in
                HStack(spacing: 8) {
                    Text(EnergyMeters.shortName(part)).font(.caption).lineLimit(1).frame(width: 74, alignment: .leading)
                    GeometryReader { proxy in
                        Capsule().fill(Color.primary.opacity(0.08))
                            .overlay(alignment: .leading) { Capsule().fill(Color.tile("amber").gradient).frame(width: max(6, proxy.size.width * (part.value ?? 0) / biggest)) }
                    }
                    .frame(height: 6)
                    Text(Reading.watts(part.value ?? 0)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
                }
            }
        }
    }
}

struct EnergyControls: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @State private var energy: DeviceHistory?
    @State private var power: DeviceHistory?

    var body: some View {
        let meters = EnergyMeters(store.snapshot?.devices ?? [])
        VStack(alignment: .leading, spacing: 20) {
            EnergyFigures(meters: meters, today: meters.today(energy?.points ?? []), price: tile.options.price, large: true).padding(.top, 8)
            if meters.main != nil {
                SheetSection(title: "Power over the last day") {
                    HistoryChart(history: power, tint: .tile("amber"), format: Reading.watts).frame(height: 200).padding(14).glassEffect(.regular, in: .rect(cornerRadius: 24))
                }
            }
            if !meters.parts.isEmpty {
                SheetSection(title: "Drawing the most") { EnergyBars(parts: meters.parts) }
            }
        }
        .task(id: store.changes) {
            if let total = meters.total, let next = try? await store.history(.sensor(total)) { energy = next }
            if let main = meters.main, let next = try? await store.history(.sensor(main)) { power = next }
        }
    }
}
