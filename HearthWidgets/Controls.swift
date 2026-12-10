import AppIntents
import SwiftUI
import WidgetKit

/// A device's state as a control shows it, read fresh each time Control Center or the Lock Screen asks, with the
/// moment a two-tap button armed by its first tap lapses.
struct ControlDevice {
    var item: DeviceItem?
    var device: Device?
    var armedUntil: Date?

    static func load(_ chosen: DeviceItem?, _ filter: DeviceItem.Filter) async -> ControlDevice {
        guard let snapshot = try? await HomeService.snapshot() else { return ControlDevice(item: chosen) }
        let device = chosen.map { snapshot.device($0.id) } ?? snapshot.devices.first(where: filter.matches)
        let armed = device.flatMap { device in device.tapCommand.flatMap { device.isSensitive($0) ? ArmedAction.expiry(device.id, .init($0)) : nil } }
        return ControlDevice(item: device.map(DeviceItem.init) ?? chosen, device: device, armedUntil: armed)
    }

    var name: String { item?.name ?? "Choose a device" }
}

/// A control's button for a lock or door: one tap to lock or close, two to unlock or open, the first showing
/// "Tap to open" until a second tap or the next time Control Center opens after it lapses. A control's button cannot
/// change its intent with the state, so both go through `ConfirmedActionIntent`, which asks for an unlocked device.
private struct AccessControlButton: ControlWidgetTemplate {
    let value: ControlDevice
    let symbol: String
    let fallback: DeviceCommand

    var body: some ControlWidgetTemplate {
        let command = value.device?.tapCommand ?? fallback
        let word = command.actionWord.lowercased()
        let armed = value.armedUntil != nil
        ControlWidgetButton(action: ConfirmedActionIntent(device: value.item ?? .placeholder, action: .init(command))) {
            Label(armed ? "Tap to \(word)" : value.device?.state.text ?? value.name, systemImage: armed ? "hand.tap.fill" : symbol)
                .controlWidgetActionHint(armed ? "Tap again to \(word)" : value.device?.isSensitive(command) == true ? "\(command.actionWord), tap twice" : command.actionWord)
        }
        .tint(.orange)
    }
}

struct PowerControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Device"

    @Parameter(title: "Device", optionsProvider: PowerOptions()) var device: DeviceItem?
}

struct PowerControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: PowerControlConfiguration) -> ControlDevice { ControlDevice(item: configuration.device) }
        func currentValue(configuration: PowerControlConfiguration) async throws -> ControlDevice { await .load(configuration.device, .power) }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.power", provider: Provider()) { value in
            ControlWidgetToggle(value.name, isOn: value.device?.isOn ?? false, action: SetPowerIntent(device: value.item ?? .placeholder, value: !(value.device?.isOn ?? false))) { on in
                Label(on ? value.device?.state.text ?? "On" : "Off", systemImage: value.item?.symbol ?? "lightbulb")
                    .contentTransition(.numericText())
            }
            .tint(.orange)
        }
        .displayName("Light or switch")
        .description("Turn a light, switch or fan on or off.")
        .promptsForUserConfiguration()
    }
}

struct GarageControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Door"

    @Parameter(title: "Door", optionsProvider: GarageOptions()) var door: DeviceItem?
}

struct GarageControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: GarageControlConfiguration) -> ControlDevice { ControlDevice(item: configuration.door) }
        func currentValue(configuration: GarageControlConfiguration) async throws -> ControlDevice { await .load(configuration.door, .garage) }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.garage", provider: Provider()) { value in
            AccessControlButton(value: value, symbol: value.device.map { TileIcons.stateSymbol($0, icon: "garage") } ?? "door.garage.closed", fallback: .cover("open"))
        }
        .displayName("Garage door")
        .description("Close the garage with a tap, or open it with two.")
    }
}

struct LockControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Lock"

    @Parameter(title: "Lock", optionsProvider: LockOptions()) var lock: DeviceItem?
}

struct LockControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: LockControlConfiguration) -> ControlDevice { ControlDevice(item: configuration.lock) }
        func currentValue(configuration: LockControlConfiguration) async throws -> ControlDevice { await .load(configuration.lock, .lock) }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.lock", provider: Provider()) { value in
            let locked = value.device.map { !$0.state.active } ?? true
            AccessControlButton(value: value, symbol: locked ? "lock.fill" : "lock.open.fill", fallback: .lock(false))
        }
        .displayName("Door lock")
        .description("Lock a door with a tap, or unlock it with two.")
    }
}

struct SceneControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Scene"

    @Parameter(title: "Scene") var scene: SceneItem?
}

struct SceneControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.scene", intent: SceneControlConfiguration.self) { configuration in
            ControlWidgetButton(action: SceneButtonIntent(scene: configuration.scene ?? .placeholder)) {
                Label(configuration.scene?.name ?? "Scene", systemImage: configuration.scene?.symbol ?? "sparkles")
            }
        }
        .displayName("Scene")
        .description("Run one of your scenes.")
        .promptsForUserConfiguration()
    }
}

struct PresetOptions: DynamicOptionsProvider {
    func results() async throws -> [String] {
        let presets = try await HomeService.snapshot(cached: true).devices.flatMap { device -> [String] in
            if case .thermostat(let e) = device { e.presets } else { [] }
        }
        return presets.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

struct ThermostatControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Thermostat"

    @Parameter(title: "Thermostat", optionsProvider: ThermostatOptions()) var thermostat: DeviceItem?
}

struct ThermostatValue {
    var item: DeviceItem?
    var reading: ClimateReading?
    var preset: String?
    var chosen: String?

    static func load(_ chosen: DeviceItem?) async -> ThermostatValue {
        let loaded = await ControlDevice.load(chosen, .thermostat)
        guard case .thermostat(let e)? = loaded.device, let item = loaded.item else { return ThermostatValue(item: loaded.item) }
        return ThermostatValue(item: item, reading: ClimateReading(e, item: item), preset: e.preset)
    }

    var on: Bool { reading.map { $0.tone != .off } ?? false }
    var summary: String { on ? [reading?.status, reading?.current.map { "\(Temperature.format($0))°" }].compactMap(\.self).joined(separator: " · ") : "Off" }
}

struct ThermostatControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: ThermostatControlConfiguration) -> ThermostatValue { ThermostatValue(item: configuration.thermostat) }
        func currentValue(configuration: ThermostatControlConfiguration) async throws -> ThermostatValue { await .load(configuration.thermostat) }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.thermostat", provider: Provider()) { value in
            ControlWidgetToggle(value.item?.name ?? "Thermostat", isOn: value.on, action: ThermostatPowerIntent(thermostat: value.item ?? .placeholder, value: !value.on)) { _ in
                Label(value.summary, systemImage: value.reading?.symbol ?? "thermometer.medium")
            }
            .tint(value.reading?.tone == .cool ? .blue : .orange)
        }
        .displayName("Thermostat")
        .description("Turn the thermostat on or off.")
        .promptsForUserConfiguration()
    }
}

struct PresetControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Thermostat preset"

    @Parameter(title: "Thermostat", optionsProvider: ThermostatOptions()) var thermostat: DeviceItem?
    @Parameter(title: "Preset", optionsProvider: PresetOptions()) var preset: String?
}

struct PresetControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: PresetControlConfiguration) -> ThermostatValue { ThermostatValue(item: configuration.thermostat, chosen: configuration.preset) }

        func currentValue(configuration: PresetControlConfiguration) async throws -> ThermostatValue {
            var value = await ThermostatValue.load(configuration.thermostat)
            value.chosen = configuration.preset
            return value
        }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.preset", provider: Provider()) { value in
            let preset = value.chosen ?? value.preset ?? "home"
            ControlWidgetButton(action: ThermostatPresetIntent(thermostat: value.item ?? .placeholder, preset: preset)) {
                Label(value.preset == preset ? "\(preset.capitalized), on" : preset.capitalized, systemImage: value.preset == preset ? "checkmark.circle.fill" : "thermometer.medium")
                    .controlWidgetActionHint("Set \(preset)")
            }
        }
        .displayName("Thermostat preset")
        .description("Put the thermostat in a preset, such as Away or Eco.")
        .promptsForUserConfiguration()
    }
}

extension DeviceItem {
    static let placeholder = DeviceItem(id: "", name: "Device", room: nil, symbol: "house")
}

extension SceneItem {
    static let placeholder = SceneItem(id: "", name: "Scene", symbol: "sparkles")
}
