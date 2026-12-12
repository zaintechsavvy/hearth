import AppIntents
import SwiftUI
import WidgetKit

struct AccessOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] { try await DeviceItem.all(.lock) + DeviceItem.all(.garage) }
}

/// The chosen device as a control shows it, read fresh each time Control Center or the Lock Screen asks, with the
/// moment a two-tap button armed by its first tap lapses. A device of another kind, such as a lock left on the
/// Accessory control from when it took any device, reads as unchosen.
struct ControlDevice {
    var item: DeviceItem?
    var device: Device?
    var armedUntil: Date?

    static func load(_ chosen: DeviceItem?, _ filters: DeviceItem.Filter...) async -> ControlDevice {
        guard let chosen, let snapshot = try? await HomeService.snapshot(), let device = snapshot.device(chosen.id) else { return ControlDevice(item: chosen) }
        guard filters.contains(where: { $0.matches(device) }) else { return ControlDevice() }
        let armed = device.tapCommand.flatMap { device.isSensitive($0) ? ArmedAction.expiry(device.id, .init($0)) : nil }
        return ControlDevice(item: DeviceItem(device), device: device, armedUntil: armed)
    }

    var symbol: String {
        guard let device else { return item?.symbol ?? "house" }
        if case .lock = device { return device.state.active ? "lock.open.fill" : "lock.fill" }
        return TileIcons.stateSymbol(device, icon: TileIcons.defaultStyle(device).icon)
    }
}

struct AccessoryControlConfiguration: ControlConfigurationIntent {
    /// The Light or switch control's name for it, so placed controls keep their device.
    static let persistentIdentifier = "PowerControlConfiguration"
    static let title: LocalizedStringResource = "Accessory"

    @Parameter(title: "Accessory", optionsProvider: PowerOptions()) var device: DeviceItem?
}

/// A light, switch or fan, toggled with a tap.
struct AccessoryControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: AccessoryControlConfiguration) -> ControlDevice { ControlDevice(item: configuration.device) }
        func currentValue(configuration: AccessoryControlConfiguration) async throws -> ControlDevice { await .load(configuration.device, .power) }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.power", provider: Provider()) { value in
            let on = value.device?.isOn ?? false
            ControlWidgetToggle(value.item?.name ?? "Choose", isOn: on, action: SetPowerIntent(device: value.item ?? .placeholder, value: !on)) { on in
                Label(on ? value.device.map { $0.state.text == "Off" ? "On" : $0.state.text } ?? "On" : "Off", systemImage: value.symbol)
                    .contentTransition(.numericText())
            }
            .tint(.orange)
        }
        .displayName("Accessory")
        .description("Turn a light, switch or fan on or off.")
        .promptsForUserConfiguration()
    }
}

struct DoorControlConfiguration: ControlConfigurationIntent {
    /// The Garage door control's name for it, so placed controls keep their door.
    static let persistentIdentifier = "GarageControlConfiguration"
    static let title: LocalizedStringResource = "Door or garage"

    @Parameter(title: "Door", optionsProvider: AccessOptions()) var door: DeviceItem?
}

/// One tap locks or closes, and unlocking or opening takes two, the first showing "Tap to open" until a second tap or
/// the next time Control Center opens after it lapses. A control's button cannot change its intent with the state, so
/// every tap goes through `ConfirmedActionIntent`, which asks for an unlocked device.
struct DoorControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: DoorControlConfiguration) -> ControlDevice { ControlDevice(item: configuration.door) }
        func currentValue(configuration: DoorControlConfiguration) async throws -> ControlDevice { await .load(configuration.door, .lock, .garage) }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.garage", provider: Provider()) { value in
            let command = value.device?.tapCommand ?? .cover("open")
            let word = command.actionWord.lowercased()
            let armed = value.armedUntil != nil
            ControlWidgetButton(action: ConfirmedActionIntent(device: value.item ?? .placeholder, action: .init(command))) {
                Label(armed ? "Tap to \(word)" : value.device?.state.text ?? value.item?.name ?? "Choose", systemImage: armed ? "hand.tap.fill" : value.symbol)
                    .contentTransition(.numericText())
                    .controlWidgetActionHint(armed ? "Tap again to \(word)" : value.device?.isSensitive(command) == true ? "\(command.actionWord), tap twice" : command.actionWord)
            }
            .tint(.orange)
        }
        .displayName("Door or garage")
        .description("Lock a door or close the garage with a tap, and unlock or open it with two.")
        .promptsForUserConfiguration()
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

extension DeviceItem {
    static let placeholder = DeviceItem(id: "", name: "Device", room: nil, symbol: "house")
}

extension SceneItem {
    static let placeholder = SceneItem(id: "", name: "Scene", symbol: "sparkles")
}
