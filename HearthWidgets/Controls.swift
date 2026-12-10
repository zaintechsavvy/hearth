import AppIntents
import SwiftUI
import WidgetKit

struct ControlOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] {
        try await HomeService.snapshot(cached: true).devices.filter { $0.available && $0.kind != "scene" && $0.tapCommand != nil }.map(DeviceItem.init)
    }
}

struct AccessoryControlConfiguration: ControlConfigurationIntent {
    /// The Light or switch control's name for it, so placed controls keep their device.
    static let persistentIdentifier = "PowerControlConfiguration"
    static let title: LocalizedStringResource = "Accessory"

    @Parameter(title: "Accessory", optionsProvider: ControlOptions()) var device: DeviceItem?
}

/// The chosen device as the control shows it, read fresh each time Control Center or the Lock Screen asks, with the
/// moment a two-tap button armed by its first tap lapses.
struct ControlDevice {
    var item: DeviceItem?
    var device: Device?
    var armedUntil: Date?

    static func load(_ chosen: DeviceItem?) async -> ControlDevice {
        guard let chosen, let snapshot = try? await HomeService.snapshot(), let device = snapshot.device(chosen.id) else { return ControlDevice(item: chosen) }
        let armed = device.tapCommand.flatMap { device.isSensitive($0) ? ArmedAction.expiry(device.id, .init($0)) : nil }
        return ControlDevice(item: DeviceItem(device), device: device, armedUntil: armed)
    }
}

/// One tap toggles a light, switch or fan, locks a door or closes a garage; unlocking or opening takes two, the first
/// showing "Tap to open" until a second tap or the next time Control Center opens after it lapses. A control's button
/// cannot change its intent with the state, so every tap goes through `ConfirmedActionIntent`, which asks for an
/// unlocked device.
struct AccessoryControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: AccessoryControlConfiguration) -> ControlDevice { ControlDevice(item: configuration.device) }
        func currentValue(configuration: AccessoryControlConfiguration) async throws -> ControlDevice { await .load(configuration.device) }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.zaintechsavvy.hearth.control.power", provider: Provider()) { value in
            let command = value.device?.tapCommand ?? .power(true)
            let word = command.actionWord.lowercased()
            let armed = value.armedUntil != nil
            ControlWidgetButton(action: ConfirmedActionIntent(device: value.item ?? .placeholder, action: .init(command))) {
                Label(armed ? "Tap to \(word)" : value.device?.state.text ?? value.item?.name ?? "Choose", systemImage: armed ? "hand.tap.fill" : value.symbol)
                    .contentTransition(.numericText())
                    .controlWidgetActionHint(armed ? "Tap again to \(word)" : value.device?.isSensitive(command) == true ? "\(command.actionWord), tap twice" : command.actionWord)
            }
            .tint(.orange)
        }
        .displayName("Accessory")
        .description("Turn a light on or off, lock a door or close the garage with a tap, and unlock or open with two.")
        .promptsForUserConfiguration()
    }
}

private extension ControlDevice {
    var symbol: String {
        guard let device else { return item?.symbol ?? "house" }
        if case .lock = device { return device.state.active ? "lock.open.fill" : "lock.fill" }
        return TileIcons.stateSymbol(device, icon: TileIcons.defaultStyle(device).icon)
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
