import AppIntents

private let confirmInApp: IntentDialog = "Confirm in Hearth."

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

struct ToggleDeviceIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle a device"
    static let description: IntentDescription? = IntentDescription("Turns a light, switch or fan on or off.")

    @Parameter(title: "Device", optionsProvider: PowerOptions()) var device: DeviceItem

    static var parameterSummary: some ParameterSummary { Summary("Toggle \(\.$device)") }

    init() {}
    init(device: DeviceItem) { self.device = device }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let current = try await HomeService.snapshot().device(device.id) else { throw APIError(status: 404, message: "\(device.name) is no longer in your home.") }
        try await HomeService.send(device.id, .power(!current.isOn))
        return .result(dialog: "\(device.name) is \(current.isOn ? "off" : "on").")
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

struct SetBrightnessIntent: AppIntent {
    static let title: LocalizedStringResource = "Set brightness"
    static let description: IntentDescription? = IntentDescription("Dims or brightens a light.")

    @Parameter(title: "Light", optionsProvider: DimmableOptions()) var light: DeviceItem
    @Parameter(title: "Brightness", inclusiveRange: (0, 100)) var brightness: Int

    static var parameterSummary: some ParameterSummary { Summary("Set \(\.$light) to \(\.$brightness)%") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await HomeService.send(light.id, .brightness(Double(brightness)))
        return .result(dialog: brightness == 0 ? "\(light.name) is off." : "\(light.name) is at \(brightness)%.")
    }
}

struct LockIntent: AppIntent {
    static let title: LocalizedStringResource = "Lock a door"

    @Parameter(title: "Lock", optionsProvider: LockOptions()) var lock: DeviceItem

    static var parameterSummary: some ParameterSummary { Summary("Lock \(\.$lock)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await HomeService.send(lock.id, .lock(true))
        return .result(dialog: "Locking \(lock.name).")
    }
}

struct UnlockIntent: AppIntent {
    static let title: LocalizedStringResource = "Unlock a door"
    static let description: IntentDescription? = IntentDescription("Unlocks a door after you confirm, with the household PIN when Hearth asks for one.")
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "Lock", optionsProvider: LockOptions()) var lock: DeviceItem

    static var parameterSummary: some ParameterSummary { Summary("Unlock \(\.$lock)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard try await IntentCommands.send(.lock(false), to: lock, by: self, canAsk: true) else { return .result(dialog: confirmInApp) }
        return .result(dialog: "Unlocking \(lock.name).")
    }
}

struct OpenGarageIntent: AppIntent {
    static let title: LocalizedStringResource = "Open the garage"
    static let description: IntentDescription? = IntentDescription("Opens a garage door or gate after you confirm, with the household PIN when Hearth asks for one.")
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "Door", optionsProvider: GarageOptions()) var door: DeviceItem?

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$door)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let door = try await GarageIntents.door(door)
        guard try await IntentCommands.send(.cover("open"), to: door, by: self, canAsk: true) else { return .result(dialog: confirmInApp) }
        return .result(dialog: "Opening \(door.name).")
    }
}

struct CloseGarageIntent: AppIntent {
    static let title: LocalizedStringResource = "Close the garage"

    @Parameter(title: "Door", optionsProvider: GarageOptions()) var door: DeviceItem?

    static var parameterSummary: some ParameterSummary { Summary("Close \(\.$door)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let door = try await GarageIntents.door(door)
        try await HomeService.send(door.id, .cover("close"))
        return .result(dialog: "Closing \(door.name).")
    }
}

private enum GarageIntents {
    /// The door asked for, or the home's only garage door when Siri was just told "the garage".
    static func door(_ chosen: DeviceItem?) async throws -> DeviceItem {
        if let chosen { return chosen }
        let doors = try await DeviceItem.all(.garage)
        guard let door = doors.first(where: { $0.symbol.hasPrefix("door.garage") }) ?? doors.first else {
            throw APIError(status: 404, message: "Hearth has no garage door.")
        }
        return door
    }
}

struct RunSceneIntent: AppIntent {
    static let title: LocalizedStringResource = "Run a scene"

    @Parameter(title: "Scene") var scene: SceneItem

    static var parameterSummary: some ParameterSummary { Summary("Run \(\.$scene)") }

    init() {}
    init(scene: SceneItem) { self.scene = scene }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await scene.run()
        return .result(dialog: "\(scene.name) is on.")
    }
}

struct SetThermostatIntent: AppIntent {
    static let title: LocalizedStringResource = "Set the thermostat"

    @Parameter(title: "Thermostat", optionsProvider: ThermostatOptions()) var thermostat: DeviceItem?
    @Parameter(title: "Temperature") var temperature: Double

    static var parameterSummary: some ParameterSummary { Summary("Set \(\.$thermostat) to \(\.$temperature)°") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let snapshot = try await HomeService.snapshot()
        let chosen = thermostat.flatMap { snapshot.device($0.id) } ?? snapshot.devices.first { $0.kind == "thermostat" }
        guard case .thermostat(let device)? = chosen else { throw APIError(status: 404, message: "Hearth has no thermostat.") }
        let target = min(device.max, max(device.min, (temperature / device.step).rounded() * device.step))
        try await HomeService.send(device.id, .targetTemperature(target))
        return .result(dialog: "\(device.name) is set to \(Temperature.format(target))°.")
    }
}

struct RoomLightsIntent: AppIntent {
    static let title: LocalizedStringResource = "Turn a room's lights on or off"

    @Parameter(title: "Room") var room: RoomItem
    @Parameter(title: "On", default: false) var on: Bool

    static var parameterSummary: some ParameterSummary { Summary("Turn the lights in \(\.$room) \(\.$on)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let lights = try await HomeService.snapshot().devices.filter { $0.kind == "light" && $0.room == room.id && $0.available && $0.isOn != on }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for light in lights { group.addTask { try await HomeService.send(light.id, .power(on)) } }
            try await group.waitForAll()
        }
        return .result(dialog: lights.isEmpty ? "The \(room.name) lights are already \(on ? "on" : "off")." : "Turned \(on ? "on" : "off") the \(room.name) lights.")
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
