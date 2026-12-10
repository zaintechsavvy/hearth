import AppIntents
import SwiftUI
import WidgetKit

/// One light, switch or fan as a big tile that a tap toggles, lit like the dashboard's when it is on, with its level.
struct DeviceWidgetView: View {
    let entry: WidgetEntry<Device>
    let family: WidgetFamily
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        if let device = entry.content {
            switch family {
            case .accessoryCircular, .accessoryRectangular, .accessoryInline:
                DeviceAccessory(device: device, family: family)
            default:
                tile(device).widgetSurface(lit: device.isOn && mode == .fullColor ? Color.tile(TileIcons.defaultStyle(device).color) : nil)
            }
        } else {
            AccessoryOr(family: family, symbol: "lightbulb", text: entry.message ?? "Choose a device in Edit Widget.")
        }
    }

    private func tile(_ device: Device) -> some View {
        let lit = device.isOn && mode == .fullColor
        let style = TileIcons.defaultStyle(device)
        return Button(intent: DeviceActionIntent(device: DeviceItem(device), action: .toggle)) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Image(systemName: TileIcons.stateSymbol(device, icon: style.icon))
                        .symbolVariant(device.isOn ? .fill : .none)
                        .contentTransition(.symbolEffect(.replace))
                        .font(.system(size: 22, weight: .medium))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(lit ? AnyShapeStyle(Color.white.opacity(0.55)) : AnyShapeStyle(Color.primary.opacity(device.isOn ? 0.2 : 0.08))))
                        .widgetAccentable()
                    Spacer(minLength: 4)
                    if device.hasLevel, device.isOn {
                        Text("\(Int(device.level.rounded()))%")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .contentTransition(.numericText(value: device.level))
                            .invalidatableContent()
                    }
                }
                Spacer(minLength: 6)
                Text(device.name).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                Text(device.isOn ? (device.room ?? "On") : "Off")
                    .font(.subheadline)
                    .opacity(0.7)
                    .lineLimit(1)
                    .contentTransition(.interpolate)
                    .invalidatableContent()
                if device.hasLevel {
                    LevelBar(level: device.level / 100).padding(.top, 8)
                }
            }
            .foregroundStyle(lit ? Color.litInk : Color.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .animation(.smooth(duration: 0.5), value: device.isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(device.name), \(device.state.text)")
    }
}

/// A light's brightness or a fan's speed as a thin bar.
struct LevelBar: View {
    let level: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule().fill(Color.primary.opacity(0.75)).frame(width: max(5, proxy.size.width * min(1, max(0, level)))).widgetAccentable()
            }
        }
        .frame(height: 5)
        .animation(.smooth(duration: 0.5), value: level)
    }
}

private struct DeviceAccessory: View {
    let device: Device
    let family: WidgetFamily

    var body: some View {
        let symbol = TileIcons.stateSymbol(device, icon: TileIcons.defaultStyle(device).icon)
        switch family {
        case .accessoryCircular:
            Button(intent: DeviceActionIntent(device: DeviceItem(device), action: .toggle)) {
                Gauge(value: device.isOn ? max(device.level, 8) : 0, in: 0...100) {
                    Text(device.name)
                } currentValueLabel: {
                    Image(systemName: symbol).symbolVariant(device.isOn ? .fill : .none).font(.title3).contentTransition(.symbolEffect(.replace))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            }
            .buttonStyle(.plain)
            .containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            Label("\(device.name) \(device.state.text.lowercased())", systemImage: symbol)
                .containerBackground(for: .widget) { Color.clear }
        default:
            Button(intent: DeviceActionIntent(device: DeviceItem(device), action: .toggle)) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(device.name, systemImage: symbol).font(.headline).symbolVariant(device.isOn ? .fill : .none).lineLimit(1).widgetAccentable()
                    Text(device.state.text).font(.subheadline).contentTransition(.numericText()).invalidatableContent()
                    if device.hasLevel { LevelBar(level: device.isOn ? device.level / 100 : 0).padding(.top, 2) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .containerBackground(for: .widget) { Color.clear }
        }
    }
}

/// A widget's message, or on the Lock Screen a symbol and a word, since accessories have no room for a sentence.
struct AccessoryOr: View {
    let family: WidgetFamily
    let symbol: String
    let text: String

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: symbol).font(.title3)
            }
            .containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            Label("Hearth", systemImage: symbol).containerBackground(for: .widget) { Color.clear }
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label("Hearth", systemImage: symbol).font(.headline)
                Text(text).font(.caption).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color.clear }
        default:
            WidgetMessage(text: text, symbol: symbol).widgetSurface()
        }
    }
}
