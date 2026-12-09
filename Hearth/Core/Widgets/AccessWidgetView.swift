import AppIntents
import SwiftUI
import WidgetKit

/// A garage door, gate or door lock: what it is doing, for how long, and the one button that changes it. Opening and
/// unlocking take two taps; closing and locking one.
struct AccessWidgetView: View {
    struct Content: Sendable {
        var device: Device
        var armedUntil: Date?
    }

    let entry: WidgetEntry<Content>
    let family: WidgetFamily
    let placeholder: String

    var body: some View {
        if let content = entry.content {
            Group {
                switch family {
                case .accessoryCircular, .accessoryRectangular, .accessoryInline: AccessAccessory(device: content.device, family: family)
                case .systemMedium: AccessMedium(content: content)
                default: AccessSmall(content: content)
                }
            }
            .environment(\.widgetDate, entry.date)
        } else {
            AccessoryOr(family: family, symbol: placeholder, text: entry.message ?? "Choose one in Edit Widget.")
        }
    }
}

private extension Device {
    var accessSymbol: String {
        switch self {
        case .cover(let e) where e.coverClass == "garage": e.state == "closed" ? "door.garage.closed" : "door.garage.open"
        case .cover(let e): e.state == "closed" ? "door.left.hand.closed" : "door.left.hand.open"
        case .lock(let e): e.state == "locked" || e.state == "locking" ? "lock.fill" : "lock.open.fill"
        default: "house"
        }
    }

    var open: Bool { available && state.active }
    var restTint: Color { if case .lock = self { Color.tile("blue") } else { .secondary } }
}

/// "Closed", or "Open 12 min" while it stays open.
private struct AccessState: View {
    let device: Device

    var body: some View {
        Group {
            if device.open, let since = device.changedDate, !["Opening", "Closing", "Locking", "Unlocking"].contains(device.state.text) {
                Text("\(device.state.text) \(Text(.currentDate, format: .offset(to: since, allowedFields: [.second, .minute, .hour, .day], maxFieldCount: 1, sign: .never)))")
            } else {
                Text(device.state.text)
            }
        }
        .contentTransition(.interpolate)
        .invalidatableContent()
    }
}

private struct AccessIllustration: View {
    let device: Device
    let size: CGFloat
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Image(systemName: device.accessSymbol)
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(mode != .fullColor ? AnyShapeStyle(.primary) : device.open ? AnyShapeStyle(Color.warm) : AnyShapeStyle(device.restTint))
            .contentTransition(.symbolEffect(.replace))
            .widgetAccentable()
    }
}

private struct AccessButton: View {
    let content: AccessWidgetView.Content
    var height: CGFloat = 36

    var body: some View {
        if content.device.available, let command = content.device.tapCommand {
            DeviceActionButton(device: DeviceItem(content.device), command: command, sensitive: content.device.isSensitive(command), armedUntil: content.armedUntil, height: height)
        }
    }
}

private struct AccessSmall: View {
    let content: AccessWidgetView.Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AccessIllustration(device: content.device, size: 34)
            Spacer(minLength: 4)
            Text(content.device.name).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            AccessState(device: content.device).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            AccessButton(content: content)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetSurface(glow: content.device.open ? Color.warm : nil)
    }
}

private struct AccessMedium: View {
    let content: AccessWidgetView.Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 14) {
            AccessIllustration(device: content.device, size: 52)
                .frame(maxWidth: 118, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(scheme == .dark ? 0.08 : 0.05)))
            VStack(alignment: .leading, spacing: 2) {
                Text(content.device.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                if let room = content.device.room { Text(room).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                Spacer(minLength: 4)
                AccessState(device: content.device).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                AccessButton(content: content, height: 40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .widgetSurface(glow: content.device.open ? Color.warm : nil)
    }
}

private struct AccessAccessory: View {
    let device: Device
    let family: WidgetFamily

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        Image(systemName: device.accessSymbol).font(.title3).contentTransition(.symbolEffect(.replace)).widgetAccentable()
                        Text(device.state.text).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(4)
                }
            case .accessoryInline:
                Label("\(device.name) \(device.state.text.lowercased())", systemImage: device.accessSymbol)
            default:
                VStack(alignment: .leading, spacing: 1) {
                    Label(device.name, systemImage: device.accessSymbol).font(.headline).lineLimit(1).widgetAccentable()
                    AccessState(device: device).font(.body.weight(.medium)).lineLimit(1)
                    if let room = device.room { Text(room).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}
