import SwiftUI
import WidgetKit

/// One reading for the Lock Screen: the garage, a lock, or the temperature indoors.
struct StatusEntry: TimelineEntry, Sendable {
    enum Kind: Sendable { case garage, lock, temperature }

    var date = Date()
    var kind: Kind
    var name: String
    var state: String
    var symbol: String
    var active = false
    var reading: Double?
    var range: ClosedRange<Double> = 10...30
    var target: Double?

    init(kind: Kind, name: String, state: String, symbol: String) {
        self.kind = kind
        self.name = name
        self.state = state
        self.symbol = symbol
    }

    init(_ kind: Kind, _ snapshot: HomeSnapshot?) {
        let placeholder = kind == .garage ? ("Garage", "door.garage.closed") : kind == .lock ? ("Lock", "lock") : ("Inside", "thermometer.medium")
        self.init(kind: kind, name: placeholder.0, state: snapshot == nil ? "Sign in" : "None", symbol: placeholder.1)
        guard let snapshot else { return }
        switch kind {
        case .garage:
            guard let device = snapshot.devices.first(where: { if case .cover(let e) = $0 { e.coverClass == "garage" } else { false } }) else { return }
            show(device, icon: "garage")
        case .lock:
            guard let device = snapshot.devices.first(where: { $0.kind == "lock" }) else { return }
            show(device, icon: "lock")
        case .temperature:
            if case .thermostat(let e)? = snapshot.devices.first(where: { $0.kind == "thermostat" && $0.available }), let current = e.current {
                name = e.name
                reading = current
                target = e.mode == "off" ? nil : e.target
                range = e.min...e.max
                active = e.action == "heating" || e.action == "cooling"
            } else if case .sensor(let e)? = snapshot.devices.first(where: { if case .sensor(let s) = $0 { s.sensorClass == "temperature" && s.value != nil } else { false } }) {
                name = e.name
                reading = e.value
            } else {
                return
            }
            state = "\(Temperature.format(reading ?? 0))°"
        }
    }

    private mutating func show(_ device: Device, icon: String) {
        name = device.name
        state = device.state.text
        active = device.state.active
        symbol = TileIcons.stateSymbol(device, icon: icon)
    }
}

struct StatusWidgetView: View {
    let entry: StatusEntry
    let family: WidgetFamily

    var body: some View {
        content.containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            if entry.kind == .temperature, let reading = entry.reading {
                Gauge(value: min(max(reading, entry.range.lowerBound), entry.range.upperBound), in: entry.range) {
                    Image(systemName: "thermometer.medium")
                } currentValueLabel: {
                    Text(Temperature.format(reading.rounded()))
                }
                .gaugeStyle(.accessoryCircular)
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        Image(systemName: entry.symbol).font(.title3).widgetAccentable()
                        Text(entry.state).font(.system(size: 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(4)
                }
            }
        case .accessoryInline:
            Label(entry.kind == .temperature ? "\(entry.state) \(entry.name.lowercased() == "inside" ? "" : entry.name)" : "\(entry.name) \(entry.state.lowercased())", systemImage: entry.symbol)
        default:
            VStack(alignment: .leading, spacing: 0) {
                Label {
                    Text(entry.name).lineLimit(1).minimumScaleFactor(0.8)
                } icon: {
                    Image(systemName: entry.symbol).symbolVariant(entry.active ? .fill : .none)
                }
                .font(.headline)
                .widgetAccentable()
                Text(detail).font(.subheadline).lineLimit(2).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var detail: String {
        guard entry.kind == .temperature, let target = entry.target else { return entry.state }
        return "\(entry.state) · set to \(Temperature.format(target))°"
    }
}
