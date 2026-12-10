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
