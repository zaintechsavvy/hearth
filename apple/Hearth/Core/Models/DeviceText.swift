import Foundation

/// What tiles and sheets say about a device, as `state-tile.tsx` and `status.ts` word it.
extension Device {
    private static let lockText = ["locked": "Locked", "unlocked": "Unlocked", "locking": "Locking", "unlocking": "Unlocking", "jammed": "Jammed", "open": "Open"]
    private static let coverText = ["open": "Open", "closed": "Closed", "opening": "Opening", "closing": "Closing", "stopped": "Stopped"]
    private static let binaryText: [String: (String, String)] = [
        "motion": ("Motion", "Clear"), "occupancy": ("Occupied", "Clear"), "leak": ("Leak", "Dry"), "smoke": ("Smoke", "Clear"), "other": ("On", "Off"),
    ]

    static let vacuumText = ["cleaning": "Cleaning", "docked": "Docked", "returning": "Going home", "paused": "Paused", "idle": "Idle", "error": "Needs help"]
    static let alarmText = [
        "disarmed": "Disarmed", "armed_home": "Armed, home", "armed_away": "Armed, away", "armed_night": "Armed, night", "armed_vacation": "Armed, vacation",
        "arming": "Arming", "pending": "Entry delay", "triggered": "Triggered", "disarming": "Disarming",
    ]

    var level: Double {
        switch self {
        case .light(let e): e.on ? e.brightness : 0
        case .fan(let e): e.on ? e.speed : 0
        case .cover(let e): e.position ?? (e.state == "closed" ? 0 : 100)
        default: isOn ? 100 : 0
        }
    }

    /// The state in a word or two, and whether it is the noteworthy one: on, unlocked, open, motion.
    var state: (text: String, active: Bool) {
        if unknown { return ("Checking", false) }
        guard available else { return ("Not responding", false) }
        switch self {
        case .light, .fan:
            return (!isOn || hasLevel && level == 0 ? "Off" : hasLevel ? "\(Int(level.rounded()))%" : "On", isOn)
        case .switch(let e):
            return (e.on ? "On" : "Off", e.on)
        case .lock(let e):
            return (Self.lockText[e.state] ?? "Unknown", e.state != "locked" && e.state != "locking")
        case .cover(let e):
            let moving = e.state == "opening" || e.state == "closing"
            if let position = e.position, position > 0, position < 100, !moving { return ("\(Int(position))% open", true) }
            return (Self.coverText[e.state] ?? "Unknown", e.state != "closed")
        case .binarySensor(let e):
            let words = Self.binaryText[e.sensorClass] ?? ("Open", "Closed")
            return (e.active ? words.0 : words.1, e.active)
        case .sensor(let e):
            guard let value = e.value else { return ("No reading", false) }
            let number = Temperature.format(value)
            if e.sensorClass == "temperature" { return ("\(number)°", false) }
            return (e.unit == "%" ? "\(number)%" : "\(number)\(e.unit.map { " \($0)" } ?? "")", false)
        case .event(let e):
            guard let last = e.last.flatMap(ISO8601.parse) else { return (e.eventClass == "doorbell" ? "No rings yet" : "No presses yet", false) }
            return ("\(e.eventClass == "doorbell" ? "Rang" : "Pressed") \(RelativeTime.string(last))", false)
        case .scene(let e):
            return (e.variant == "button" ? "Press" : "Run", false)
        case .thermostat(let e):
            return (e.mode == "off" ? "Off" : e.mode.capitalized, e.mode != "off")
        case .person(let e):
            return (e.home ? "Home" : e.place ?? "Away", e.home)
        case .vacuum(let e):
            return ((Self.vacuumText[e.state] ?? e.state.capitalized) + (e.battery.map { " · \(Int($0))%" } ?? ""), e.state == "cleaning" || e.state == "returning")
        case .alarm(let e):
            return (Self.alarmText[e.state] ?? e.state.capitalized, e.state != "disarmed")
        case .todo(let e):
            return (e.open == 0 ? "All done" : "\(e.open) to get", e.open > 0)
        case .mediaPlayer(let e):
            return (e.title ?? (e.state == "playing" ? "Playing" : "Not playing"), e.playing)
        case .other:
            return ("", false)
        }
    }

    /// The command a tap sends, or nil for a tile that only shows a reading.
    var tapCommand: DeviceCommand? {
        switch self {
        case .light, .switch, .fan: .power(!isOn)
        case .lock(let e): .lock(e.state != "locked" && e.state != "locking")
        case .cover(let e): .cover(e.state == "opening" && e.canStop ? "stop" : e.state == "closed" || e.state == "closing" ? "open" : "close")
        case .scene: .activate
        default: nil
        }
    }
}

extension DeviceCommand {
    /// The word on a card's button: what a tap does next.
    var actionWord: String {
        switch self {
        case .lock(let locked): locked ? "Lock" : "Unlock"
        case .cover(let action): action == "open" ? "Open" : action == "stop" ? "Stop" : "Close"
        case .power(let on): on ? "Turn on" : "Turn off"
        default: "Run"
        }
    }
}

enum RelativeTime {
    static func string(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 60 { return "just now" }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return "\(minutes)m ago" }
        let hours = Int((Double(minutes) / 60).rounded())
        if hours < 24 { return "\(hours)h ago" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    static func clock(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) { return time }
        if calendar.isDateInYesterday(date) { return "Yesterday \(time)" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}
