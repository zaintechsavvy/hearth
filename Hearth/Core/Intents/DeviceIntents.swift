import AppIntents
import WidgetKit

enum IntentCommands {
    /// Sends a command, confirming anything that opens the home first. Siri asks out loud when the household holds to
    /// confirm; the PIN, and any other confirmation from a widget or control, continue in the app. A second tap on an
    /// armed widget or control button is the hold, so `confirmed` sends it unless the household uses a PIN. Returns false
    /// when the app took over.
    @MainActor
    static func send(_ command: DeviceCommand, to item: DeviceItem, by intent: some AppIntent, canAsk: Bool, confirmed: Bool = false) async throws -> Bool {
        let snapshot = try await HomeService.snapshot()
        guard let device = snapshot.device(item.id) else { throw APIError(status: 404, message: "\(item.name) is no longer in your home.") }
        if device.isSensitive(command), !(confirmed && snapshot.openMethod != "pin") {
            let verb = command.actionWord.lowercased()
            if canAsk, snapshot.openMethod != "pin" {
                try await intent.requestConfirmation(actionName: .go, dialog: "\(command.actionWord) \(device.name)?")
            } else {
                try await intent.continueInForeground("Confirm in Hearth to \(verb) \(device.name).", alwaysConfirm: false)
                IntentInbox.post(PendingCommand(deviceId: device.id, command: command))
                return false
            }
        }
        try await HomeService.send(device.id, command)
        return true
    }
}

/// Sets a light, switch or fan on or off; the action behind the Control Center toggle.
struct SetPowerIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Turn a device on or off"

    @Parameter(title: "Device", optionsProvider: PowerOptions()) var device: DeviceItem
    @Parameter(title: "On") var value: Bool

    static var parameterSummary: some ParameterSummary { Summary("Turn \(\.$device) \(\.$value)") }

    init() {}
    init(device: DeviceItem, value: Bool) { self.device = device; self.value = value }

    func perform() async throws -> some IntentResult {
        try await HomeService.send(device.id, .power(value))
        return .result()
    }
}

/// What a widget or control button does to a device: a fixed action, so a closed garage's button means open. Anything
/// that opens the home continues in the app to be confirmed.
struct DeviceActionIntent: AppIntent {
    enum Action: String, AppEnum {
        case toggle, lock, unlock, open, close, stop

        static let typeDisplayRepresentation: TypeDisplayRepresentation = "Action"
        static let caseDisplayRepresentations: [Action: DisplayRepresentation] = [
            .toggle: "Toggle", .lock: "Lock", .unlock: "Unlock", .open: "Open", .close: "Close", .stop: "Stop",
        ]
    }

    static let title: LocalizedStringResource = "Control a device"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "Device") var device: DeviceItem
    @Parameter(title: "Action") var action: Action

    init() {}
    init(device: DeviceItem, action: Action) { self.device = device; self.action = action }

    func perform() async throws -> some IntentResult {
        guard let command = try await action.command(for: device) else { return .result() }
        _ = try await IntentCommands.send(command, to: device, by: self, canAsk: false)
        return .result()
    }
}

/// Opens or unlocks from a widget or control in two taps: the first arms the button for a few seconds, and a second
/// inside that window sends it. It runs only on an unlocked device, and a household PIN is still asked for in the app.
/// Anything else, such as closing or locking from a control whose button cannot switch intents, is sent at once.
struct ConfirmedActionIntent: AppIntent {
    static let title: LocalizedStringResource = "Open or unlock a device"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "Device") var device: DeviceItem
    @Parameter(title: "Action") var action: DeviceActionIntent.Action

    init() {}
    init(device: DeviceItem, action: DeviceActionIntent.Action) { self.device = device; self.action = action }

    func perform() async throws -> some IntentResult {
        guard let command = try await action.command(for: device) else { return .result() }
        let id = ArmedAction.id(device.id, action)
        if try await HomeService.snapshot().device(device.id)?.isSensitive(command) ?? true, !ArmedAction.take(id) {
            ArmedAction.arm(id)
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            return .result()
        }
        _ = try await IntentCommands.send(command, to: device, by: self, canAsk: false, confirmed: true)
        return .result()
    }
}

/// Runs a scene from a widget or control. The Siri and Shortcuts actions live only in the app, so the system runs them
/// there, beside the `AppShortcutsProvider`; this one is all the widget extension declares for scenes.
struct SceneButtonIntent: AppIntent {
    static let title: LocalizedStringResource = "Run a scene"
    static let isDiscoverable = false

    @Parameter(title: "Scene") var scene: SceneItem

    init() {}
    init(scene: SceneItem) { self.scene = scene }

    func perform() async throws -> some IntentResult {
        try await scene.run()
        return .result()
    }
}

extension DeviceActionIntent.Action {
    @MainActor
    func command(for device: DeviceItem) async throws -> DeviceCommand? {
        switch self {
        case .toggle: try await HomeService.snapshot().device(device.id).map { .power(!$0.isOn) }
        case .lock, .unlock: .lock(self == .lock)
        case .open, .close, .stop: .cover(rawValue)
        }
    }

    init(_ command: DeviceCommand) {
        switch command {
        case .lock(let locked): self = locked ? .lock : .unlock
        case .cover(let action): self = Self(rawValue: action) ?? .open
        default: self = .toggle
        }
    }
}
