import AppIntents
import SwiftUI
import WidgetKit

/// A thermostat, or failing one a temperature sensor, as the widgets read it, warm or cool as the dashboard tints it.
struct ClimateReading: Sendable, Hashable {
    enum Tone: Sendable { case warm, cool, neutral, off }

    var item: DeviceItem?
    var name: String
    var current: Double?
    var target: Double?
    var range: ClosedRange<Double> = 10...30
    var mode = "off"
    var humidity: Double?
    var tone = Tone.neutral
    var working = false
    var status = ""

    init(_ thermostat: Entity<Thermostat>, item: DeviceItem) {
        let e = thermostat.fields
        let off = e.mode == "off" || !thermostat.available
        let demand = (e.target ?? 0) - (e.current ?? e.target ?? 0)
        let heating = !off && (e.action == "heating" || e.action == nil && ["heat", "auto"].contains(e.mode) && demand > 0.3)
        let cooling = !off && (e.action == "cooling" || e.action == nil && ["cool", "auto"].contains(e.mode) && demand < -0.3)
        self.item = item
        name = thermostat.name
        current = e.current
        target = off ? nil : e.target
        range = e.min...max(e.min + 1, e.max)
        mode = e.mode
        humidity = e.humidity
        tone = off ? .off : heating || e.mode == "heat" ? .warm : cooling || e.mode == "cool" ? .cool : .neutral
        working = heating || cooling
        status = !thermostat.available ? "Not responding" : off ? "Off" : heating ? "Heating" : cooling ? "Cooling" : e.mode == "dry" ? "Drying" : e.mode == "fan" ? "Fan only" : "Holding"
    }

    init(sensor name: String, value: Double) {
        self.name = name
        current = value
        tone = .off
        status = "Indoor"
    }

    var color: Color? {
        switch tone {
        case .warm: .warm
        case .cool: .cool
        default: nil
        }
    }

    var symbol: String { ThermostatSymbols.mode[mode] ?? "thermometer.medium" }
}

enum ThermostatSymbols {
    static let mode = ["off": "power", "heat": "flame", "cool": "snowflake", "auto": "thermometer.sun", "dry": "drop", "fan": "fan"]
}

struct ThermostatWidgetView: View {
    let entry: WidgetEntry<ClimateReading>
    let family: WidgetFamily

    var body: some View {
        if let reading = entry.content {
            switch family {
            case .accessoryCircular, .accessoryRectangular, .accessoryInline: ClimateAccessory(reading: reading, family: family)
            case .systemMedium: ClimateMedium(reading: reading)
            default: ClimateSmall(reading: reading)
            }
        } else {
            AccessoryOr(family: family, symbol: "thermometer.medium", text: entry.message ?? "Choose a thermostat in Edit Widget.")
        }
    }
}

/// The dashboard dial in miniature: a 270 degree arc, cooler to the left and warmer to the right, filled to the setpoint.
private struct MiniDial: View {
    let reading: ClimateReading
    let lineWidth: CGFloat
    @Environment(\.widgetRenderingMode) private var mode

    private var fraction: Double {
        guard let value = reading.target ?? reading.current else { return 0 }
        return min(1, max(0, (value - reading.range.lowerBound) / (reading.range.upperBound - reading.range.lowerBound)))
    }

    var body: some View {
        let arc = Circle().trim(from: 0, to: 0.75).rotation(.degrees(135))
        ZStack {
            arc.stroke(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            if reading.target != nil {
                Circle().trim(from: 0, to: 0.75 * fraction).rotation(.degrees(135))
                    .stroke(mode == .fullColor ? AnyShapeStyle(reading.color ?? .primary.opacity(0.6)) : AnyShapeStyle(.primary), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .widgetAccentable()
            }
        }
        .padding(lineWidth / 2)
        .animation(.smooth(duration: 0.6), value: fraction)
    }
}

private struct DialFigure: View {
    let reading: ClimateReading
    let size: CGFloat
    var showsIndoor = true

    var body: some View {
        VStack(spacing: 0) {
            Text("\(Temperature.format(reading.target ?? reading.current ?? 0))°")
                .font(.system(size: size, weight: .medium, design: .rounded).monospacedDigit())
                .contentTransition(.numericText(value: reading.target ?? reading.current ?? 0))
                .invalidatableContent()
            Text(reading.target == nil || !showsIndoor ? reading.status : reading.current.map { "Indoor \(Temperature.format($0))°" } ?? reading.status)
                .font(.system(size: max(11, size * 0.32), weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
    }
}

private struct StepButton: View {
    let reading: ClimateReading
    let warmer: Bool
    var size: CGFloat = 32

    var body: some View {
        if let item = reading.item, reading.target != nil {
            Button(intent: ThermostatStepIntent(thermostat: item, warmer: warmer)) {
                WidgetIconLabel(symbol: warmer ? "plus" : "minus", size: size)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(warmer ? "Warmer" : "Cooler")
        } else {
            Color.clear.frame(width: size, height: size)
        }
    }
}

private struct ClimateSmall: View {
    let reading: ClimateReading

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(reading.name).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                if reading.target != nil, let current = reading.current {
                    Label("\(Temperature.format(current))°", systemImage: "house")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .labelStyle(TightLabel())
                        .contentTransition(.numericText(value: current))
                }
            }
            ZStack {
                MiniDial(reading: reading, lineWidth: 7)
                DialFigure(reading: reading, size: 28, showsIndoor: false)
            }
            .frame(maxWidth: 100, maxHeight: .infinity)
            .padding(.top, 4)
            HStack {
                StepButton(reading: reading, warmer: false)
                Spacer(minLength: 0)
                StepButton(reading: reading, warmer: true)
            }
            .padding(.top, -12)
        }
        .widgetSurface(glow: reading.working ? reading.color : nil, from: reading.tone == .cool ? .bottom : .top)
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) { configuration.icon.imageScale(.small); configuration.title }
    }
}

private struct ClimateMedium: View {
    let reading: ClimateReading

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                MiniDial(reading: reading, lineWidth: 9)
                DialFigure(reading: reading, size: 36).padding(.top, 6)
            }
            .aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 2) {
                Text(reading.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Label {
                    Text(reading.target.map { "\(reading.status) to \(Temperature.format($0))°" } ?? reading.status).contentTransition(.numericText())
                } icon: {
                    Image(systemName: reading.symbol).foregroundStyle(reading.color ?? .secondary).widgetAccentable()
                }
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                if let humidity = reading.humidity {
                    Text("Humidity \(Int(humidity.rounded()))%").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                HStack(spacing: 10) {
                    StepButton(reading: reading, warmer: false, size: 40)
                    StepButton(reading: reading, warmer: true, size: 40)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .widgetSurface(glow: reading.working ? reading.color : nil, from: reading.tone == .cool ? .bottom : .top)
    }
}

private struct ClimateAccessory: View {
    let reading: ClimateReading
    let family: WidgetFamily

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                if let current = reading.current {
                    Gauge(value: min(max(current, reading.range.lowerBound), reading.range.upperBound), in: reading.range) {
                        Image(systemName: reading.symbol)
                    } currentValueLabel: {
                        Text(Temperature.format(current.rounded())).contentTransition(.numericText(value: current))
                    }
                    .gaugeStyle(.accessoryCircular)
                    .widgetAccentable()
                } else {
                    AccessoryOr(family: family, symbol: "thermometer.medium", text: "")
                }
            case .accessoryInline:
                Label("\(reading.current.map { "\(Temperature.format($0))°" } ?? "--") \(reading.name)", systemImage: reading.symbol)
            default:
                VStack(alignment: .leading, spacing: 1) {
                    Label(reading.name, systemImage: reading.symbol).font(.headline).lineLimit(1).widgetAccentable()
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(reading.current.map { "\(Temperature.format($0))°" } ?? "--").font(.title3.weight(.semibold)).fixedSize().contentTransition(.numericText())
                        Text(reading.target.map { "to \(Temperature.format($0))°" } ?? reading.status).font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}
