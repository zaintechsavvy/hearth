import AppIntents

private let confirmInApp: IntentDialog = "Confirm in Hearth."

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
