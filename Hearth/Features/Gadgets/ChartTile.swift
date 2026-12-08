import SwiftUI

/// A reading with its last day drawn under it, and the day's low and high. Tapping opens the full history.
struct ChartTile: View {
    let tile: Tile
    let sensor: Entity<Sensor>
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var history: DeviceHistory?

    private var name: String { tile.label ?? sensor.name }
    private var tint: Color { Color.tile(tile.color ?? "teal") }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(range).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(Reading.format(sensor, sensor.value)).font(.title2.weight(.medium)).monospacedDigit().contentTransition(.numericText())
            }
            HistoryChart(history: history, tint: tint, axis: false) { Reading.format(sensor, $0) }
                .frame(maxHeight: .infinity)
        }
        .padding(16)
        .tileSurface(.rest)
        .opacity(sensor.available ? 1 : 0.55)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(Reading.format(sensor, sensor.value)). \(range)")
        .task(id: store.changes) { if let next = try? await store.history(.sensor(sensor)) { history = next } }
    }

    private var range: String {
        guard let low = history?.min, let high = history?.max else { return "Last 24 hours" }
        return "Low \(Reading.format(sensor, low)) · High \(Reading.format(sensor, high))"
    }
}

struct ChartControls: View {
    let sensor: Entity<Sensor>
    var tint: Color = .tile("teal")
    @Environment(HomeStore.self) private var store
    @State private var range = "24h"
    @State private var history: DeviceHistory?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(Reading.format(sensor, sensor.value)).font(.system(size: 52, weight: .medium)).monospacedDigit().padding(.top, 8)
            Picker("Range", selection: $range) {
                Text("Day").tag("24h")
                Text("Week").tag("7d")
                Text("Month").tag("30d")
            }
            .pickerStyle(.segmented)
            HistoryChart(history: history, tint: tint) { Reading.format(sensor, $0) }
                .frame(height: 240)
                .padding(16)
                .glassEffect(.regular, in: .rect(cornerRadius: 24))
            if let history {
                HStack {
                    figure("Low", history.min)
                    figure("Average", history.average)
                    figure("High", history.max)
                }
            }
        }
        .task(id: range) { history = nil; history = try? await store.history(.sensor(sensor), range: range) }
    }

    private func figure(_ label: String, _ value: Double?) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(Reading.format(sensor, value)).font(.headline.weight(.medium)).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}
