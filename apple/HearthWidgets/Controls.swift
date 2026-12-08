import AppIntents
import SwiftUI
import WidgetKit

/// A device's state as a control shows it, read fresh each time Control Center or the Lock Screen asks.
struct ControlDevice {
    var item: DeviceItem?
    var device: Device?

    static func load(_ chosen: DeviceItem?, _ filter: DeviceItem.Filter) async -> ControlDevice {
        guard let snapshot = try? await HomeService.snapshot() else { return ControlDevice(item: chosen) }
        let device = chosen.map { snapshot.device($0.id) } ?? snapshot.devices.first(where: filter.matches)
        return ControlDevice(item: device.map(DeviceItem.init) ?? chosen, device: device)
    }

    var name: String { item?.name ?? "Choose a device" }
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
                Label(on ? "On" : "Off", systemImage: value.item?.symbol ?? "lightbulb")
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
            let command = value.device?.tapCommand ?? .cover("open")
            ControlWidgetButton(action: DeviceActionIntent(device: value.item ?? .placeholder, action: .init(command))) {
                Label(value.device?.state.text ?? value.name, systemImage: value.device.map { TileIcons.stateSymbol($0, icon: "garage") } ?? "door.garage.closed")
                    .controlWidgetActionHint(command.actionWord)
            }
        }
        .displayName("Garage door")
        .description("Open or close the garage. Opening is confirmed in Hearth.")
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
            ControlWidgetToggle(value.name, isOn: locked, action: SetLockIntent(lock: value.item ?? .placeholder, value: !locked)) { locked in
                Label(locked ? "Locked" : "Unlocked", systemImage: locked ? "lock.fill" : "lock.open")
            }
            .tint(.blue)
        }
        .displayName("Door lock")
        .description("Lock or unlock a door. Unlocking is confirmed in Hearth.")
    }
}

struct SceneControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Scene"

    @Parameter(title: "Scene") var scene: SceneItem?
}

struct SceneControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.scene", intent: SceneControlConfiguration.self) { configuration in
            ControlWidgetButton(action: RunSceneIntent(scene: configuration.scene ?? .placeholder)) {
                Label(configuration.scene?.name ?? "Scene", systemImage: configuration.scene?.symbol ?? "sparkles")
            }
        }
        .displayName("Scene")
        .description("Run one of your scenes.")
        .promptsForUserConfiguration()
    }
}

extension DeviceItem {
    static let placeholder = DeviceItem(id: "", name: "Device", room: nil, symbol: "house")
}

extension SceneItem {
    static let placeholder = SceneItem(id: "", name: "Scene", symbol: "sparkles")
}

extension DeviceActionIntent.Action {
    init(_ command: DeviceCommand) {
        switch command {
        case .lock(let locked): self = locked ? .lock : .unlock
        case .cover(let action): self = Self(rawValue: action) ?? .open
        default: self = .toggle
        }
    }
}
