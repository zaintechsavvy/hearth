import AppIntents

/// Nudges a thermostat's target by a degree from its widget.
struct ThermostatStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Nudge the thermostat"
    static let isDiscoverable = false

    @Parameter(title: "Thermostat") var thermostat: DeviceItem
    @Parameter(title: "Warmer") var warmer: Bool

    init() {}
    init(thermostat: DeviceItem, warmer: Bool) { self.thermostat = thermostat; self.warmer = warmer }

    func perform() async throws -> some IntentResult {
        guard case .thermostat(let device)? = try await HomeService.snapshot().device(thermostat.id), let target = device.target else { return .result() }
        let next = min(device.max, max(device.min, ((target + (warmer ? 1 : -1)) / device.step).rounded() * device.step))
        if next != target { try await HomeService.send(device.id, .targetTemperature(next)) }
        return .result()
    }
}

/// Turns a thermostat on or off; the action behind its Control Center toggle.
struct ThermostatPowerIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Turn the thermostat on or off"
    static let isDiscoverable = false

    @Parameter(title: "Thermostat") var thermostat: DeviceItem
    @Parameter(title: "On") var value: Bool

    init() {}
    init(thermostat: DeviceItem, value: Bool) { self.thermostat = thermostat; self.value = value }

    func perform() async throws -> some IntentResult {
        try await HomeService.send(thermostat.id, .power(value))
        return .result()
    }
}

/// Puts a thermostat in one of its presets, such as Away or Eco.
struct ThermostatPresetIntent: AppIntent {
    static let title: LocalizedStringResource = "Set a thermostat preset"
    static let isDiscoverable = false

    @Parameter(title: "Thermostat") var thermostat: DeviceItem
    @Parameter(title: "Preset") var preset: String

    init() {}
    init(thermostat: DeviceItem, preset: String) { self.thermostat = thermostat; self.preset = preset }

    func perform() async throws -> some IntentResult {
        try await HomeService.send(thermostat.id, .thermostatPreset(preset))
        return .result()
    }
}

/// Turns off everything on in a room: its lights, switches and fans.
struct RoomOffIntent: AppIntent {
    static let title: LocalizedStringResource = "Turn a room off"
    static let isDiscoverable = false

    @Parameter(title: "Room") var room: RoomItem

    init() {}
    init(room: RoomItem) { self.room = room }

    func perform() async throws -> some IntentResult {
        for device in try await HomeService.snapshot().devices where device.room == room.id && device.available && device.isOn {
            try await HomeService.send(device.id, .power(false))
        }
        return .result()
    }
}

/// Plays, pauses or skips on a speaker from the Now Playing widget.
struct MediaButtonIntent: AppIntent {
    enum Action: String, AppEnum {
        case play, pause, next, previous

        static let persistentIdentifier = "MediaButtonAction"
        static let typeDisplayRepresentation: TypeDisplayRepresentation = "Action"
        static let caseDisplayRepresentations: [Action: DisplayRepresentation] = [.play: "Play", .pause: "Pause", .next: "Next", .previous: "Previous"]

        var command: MediaCommand {
            switch self {
            case .play: .play
            case .pause: .pause
            case .next: .next
            case .previous: .previous
            }
        }
    }

    static let title: LocalizedStringResource = "Control the music"
    static let isDiscoverable = false

    @Parameter(title: "Speaker") var speaker: DeviceItem
    @Parameter(title: "Action") var action: Action

    init() {}
    init(speaker: DeviceItem, action: Action) { self.speaker = speaker; self.action = action }

    func perform() async throws -> some IntentResult {
        try await HomeService.send(speaker.id, .media(action.command))
        return .result()
    }
}

/// Opens a camera live in the app from its widget.
struct OpenCameraIntent: AppIntent {
    static let title: LocalizedStringResource = "Open a camera"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "Camera") var camera: CameraItem

    init() {}
    init(camera: CameraItem) { self.camera = camera }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentInbox.show(camera: camera.id)
        return .result()
    }
}
