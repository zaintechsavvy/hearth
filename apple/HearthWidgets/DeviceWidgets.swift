import AppIntents
import SwiftUI
import WidgetKit

private let accessories: [WidgetFamily] = [.accessoryCircular, .accessoryRectangular, .accessoryInline]

private func chosen(_ item: DeviceItem?, _ filter: DeviceItem.Filter, in snapshot: HomeSnapshot) -> Device? {
    item.map { snapshot.device($0.id) } ?? snapshot.devices.first { $0.available && filter.matches($0) }
}

struct DeviceConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Device"
    static let description = IntentDescription("Choose a light, switch or fan.")

    @Parameter(title: "Device", optionsProvider: PowerOptions()) var device: DeviceItem?
}

struct DeviceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.device", intent: DeviceConfiguration.self, provider: HomeProvider<DeviceConfiguration, Device>(
            make: { configuration, snapshot in chosen(configuration.device, .power, in: snapshot) }
        )) { entry in
            FamilyView { DeviceWidgetView(entry: entry, family: $0) }
        }
        .configurationDisplayName("Device")
        .description("Turn a light, switch or fan on or off, and see how bright it is.")
        .supportedFamilies([.systemSmall] + accessories)
    }
}

/// The provider for a garage, gate or lock, whose open or unlock button is armed for a few seconds after a first tap.
private func accessProvider<Intent: WidgetConfigurationIntent>(_ pick: @escaping @Sendable (Intent) -> DeviceItem?, _ filter: DeviceItem.Filter) -> HomeProvider<Intent, AccessWidgetView.Content> {
    HomeProvider(
        make: { configuration, snapshot in
            chosen(pick(configuration), filter, in: snapshot).map { device in
                let command = device.tapCommand
                let armed = command.flatMap { device.isSensitive($0) ? ArmedAction.expiry(device.id, .init($0)) : nil }
                return AccessWidgetView.Content(device: device, armedUntil: armed)
            }
        },
        refresh: { ["Opening", "Closing", "Locking", "Unlocking"].contains($0.device.state.text) ? 20 : 15 * 60 },
        armed: { [$0.armedUntil].compactMap(\.self) },
        lapse: { content, date in content.armedUntil.map { $0 <= date } == true ? AccessWidgetView.Content(device: content.device) : content }
    )
}

struct GarageConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Garage or gate"
    static let description = IntentDescription("Choose a garage door, gate or door.")

    @Parameter(title: "Door", optionsProvider: GarageOptions()) var door: DeviceItem?
}

struct GarageWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.status.garage", intent: GarageConfiguration.self, provider: accessProvider(\.door, .garage)) { entry in
            FamilyView { AccessWidgetView(entry: entry, family: $0, placeholder: "door.garage.closed") }
        }
        .configurationDisplayName("Garage or gate")
        .description("See whether the garage or gate is open, and open it with two taps or close it with one.")
        .supportedFamilies([.systemSmall, .systemMedium] + accessories)
    }
}

struct LockConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Door lock"
    static let description = IntentDescription("Choose a lock.")

    @Parameter(title: "Lock", optionsProvider: LockOptions()) var lock: DeviceItem?
}

struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.status.lock", intent: LockConfiguration.self, provider: accessProvider(\.lock, .lock)) { entry in
            FamilyView { AccessWidgetView(entry: entry, family: $0, placeholder: "lock") }
        }
        .configurationDisplayName("Door lock")
        .description("See whether a door is locked, and unlock it with two taps or lock it with one.")
        .supportedFamilies([.systemSmall, .systemMedium] + accessories)
    }
}

struct ThermostatConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Thermostat"
    static let description = IntentDescription("Choose a thermostat.")

    @Parameter(title: "Thermostat", optionsProvider: ThermostatOptions()) var thermostat: DeviceItem?
}

struct ThermostatWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.status.temperature", intent: ThermostatConfiguration.self, provider: HomeProvider<ThermostatConfiguration, ClimateReading>(
            make: { configuration, snapshot in
                if case .thermostat(let thermostat)? = chosen(configuration.thermostat, .thermostat, in: snapshot) {
                    return ClimateReading(thermostat, item: DeviceItem(.thermostat(thermostat)))
                }
                guard configuration.thermostat == nil, case .sensor(let sensor)? = snapshot.devices.first(where: {
                    if case .sensor(let s) = $0 { s.sensorClass == "temperature" && s.value != nil && s.available } else { false }
                }), let value = sensor.value else { return nil }
                return ClimateReading(sensor: sensor.name, value: value)
            }
        )) { entry in
            FamilyView { ThermostatWidgetView(entry: entry, family: $0) }
        }
        .configurationDisplayName("Thermostat")
        .description("See the temperature inside, and nudge the thermostat a degree warmer or cooler.")
        .supportedFamilies([.systemSmall, .systemMedium] + accessories)
    }
}
