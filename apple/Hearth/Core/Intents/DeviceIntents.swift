import AppIntents

enum IntentCommands {
    /// Sends a command, confirming anything that opens the home first. Siri asks out loud when the household holds to
    /// confirm; the PIN, and any confirmation from a widget or control, continue in the app. Returns false when the app
    /// took over.
    @MainActor
    static func send(_ command: DeviceCommand, to item: DeviceItem, by intent: some AppIntent, canAsk: Bool) async throws -> Bool {
        let snapshot = try await HomeService.snapshot()
        guard let device = snapshot.device(item.id) else { throw APIError(status: 404, message: "\(item.name) is no longer in your home.") }
        if device.isSensitive(command) {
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
        let command: DeviceCommand
        switch action {
        case .toggle:
            guard let current = try await HomeService.snapshot().device(device.id) else { return .result() }
            command = .power(!current.isOn)
        case .lock, .unlock: command = .lock(action == .lock)
        case .open, .close, .stop: command = .cover(action.rawValue)
        }
        _ = try await IntentCommands.send(command, to: device, by: self, canAsk: false)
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

/// Locks or unlocks; the action behind the Control Center lock. Unlocking continues in the app to be confirmed.
struct SetLockIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Lock or unlock a door"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "Lock", optionsProvider: LockOptions()) var lock: DeviceItem
    @Parameter(title: "Locked") var value: Bool

    init() {}
    init(lock: DeviceItem, value: Bool) { self.lock = lock; self.value = value }

    func perform() async throws -> some IntentResult {
        _ = try await IntentCommands.send(.lock(value), to: lock, by: self, canAsk: false)
        return .result()
    }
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
