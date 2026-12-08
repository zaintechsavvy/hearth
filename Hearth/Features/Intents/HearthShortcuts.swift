import AppIntents

/// Siri phrases that work as soon as the app is installed, with no setup in Shortcuts.
struct HearthShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .orange

    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenGarageIntent(), phrases: [
            "Open the garage in \(.applicationName)", "Open the garage with \(.applicationName)", "Open \(\.$door) with \(.applicationName)",
        ], shortTitle: "Open garage", systemImageName: "door.garage.open")
        AppShortcut(intent: CloseGarageIntent(), phrases: [
            "Close the garage in \(.applicationName)", "Close the garage with \(.applicationName)", "Close \(\.$door) with \(.applicationName)",
        ], shortTitle: "Close garage", systemImageName: "door.garage.closed")
        AppShortcut(intent: LockIntent(), phrases: ["Lock \(\.$lock) with \(.applicationName)", "Lock the door with \(.applicationName)"],
                    shortTitle: "Lock", systemImageName: "lock")
        AppShortcut(intent: UnlockIntent(), phrases: ["Unlock \(\.$lock) with \(.applicationName)", "Unlock the door with \(.applicationName)"],
                    shortTitle: "Unlock", systemImageName: "lock.open")
        AppShortcut(intent: RunSceneIntent(), phrases: ["Run \(\.$scene) in \(.applicationName)", "Start \(\.$scene) with \(.applicationName)"],
                    shortTitle: "Run scene", systemImageName: "sparkles")
        AppShortcut(intent: ToggleDeviceIntent(), phrases: ["Toggle \(\.$device) in \(.applicationName)", "Switch \(\.$device) with \(.applicationName)"],
                    shortTitle: "Toggle", systemImageName: "power")
        AppShortcut(intent: SetBrightnessIntent(), phrases: ["Dim \(\.$light) with \(.applicationName)", "Set brightness in \(.applicationName)"],
                    shortTitle: "Brightness", systemImageName: "sun.max")
        AppShortcut(intent: SetThermostatIntent(), phrases: ["Set the thermostat in \(.applicationName)", "Change the temperature with \(.applicationName)"],
                    shortTitle: "Thermostat", systemImageName: "thermometer.medium")
        AppShortcut(intent: RoomLightsIntent(), phrases: ["Turn off the \(\.$room) lights with \(.applicationName)", "\(.applicationName) lights in \(\.$room)"],
                    shortTitle: "Room lights", systemImageName: "lightbulb.2")
    }
}
