import AppIntents

enum IntentCommands {
    /// Sends a command, confirming anything that opens the home first. Siri asks out loud when the household holds to
    /// confirm; the PIN, and any confirmation Siri cannot ask for, continue in the app. Returns false when the app took over.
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

/// Sets a light, switch or fan on or off.
struct SetPowerIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Turn a device on or off"

    @Parameter(title: "Device", optionsProvider: PowerOptions()) var device: DeviceItem
    @Parameter(title: "On") var value: Bool

    static var parameterSummary: some ParameterSummary { Summary("Turn \(\.$device) \(\.$value)") }

    init() {}

    func perform() async throws -> some IntentResult {
        try await HomeService.send(device.id, .power(value))
        return .result()
    }
}
