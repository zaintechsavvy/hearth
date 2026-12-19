import Foundation

/// Ports `automations/options.ts` and `summarize`: what a rule can watch and do with each device, and the rule as one sentence.
enum AutomationOptions {
    struct MatchOption: Hashable {
        var key: String
        var label: String
        var match: Automation.Match
    }

    struct ValueRange: Hashable {
        var min: Double
        var max: Double
        var step: Double
        var unit: String
    }

    struct CommandOption: Hashable {
        var key: String
        var label: String
        var command: DeviceCommand
        var value: ValueRange?
    }

    private static let entry: Set<String> = ["door", "window", "garage", "opening"]
    /// Matches that start on a press rather than a state, so they cannot be a condition or be held for minutes.
    static let presses: Set<String> = ["rang", "double", "long"]

    static func matches(_ device: Device) -> [MatchOption] {
        func plain(_ key: String, _ label: String) -> MatchOption { MatchOption(key: key, label: label, match: .init(is: key)) }
        let offline = plain("offline", "goes offline")
        switch device {
        case .light, .switch, .fan: return [plain("on", "turns on"), plain("off", "turns off"), offline]
        case .lock: return [plain("unlocked", "unlocks"), plain("locked", "locks"), offline]
        case .cover: return [plain("open", "opens"), plain("closed", "closes"), offline]
        case .binarySensor(let e):
            if entry.contains(e.sensorClass) { return [plain("open", "opens"), plain("closed", "closes"), offline] }
            return [plain("active", e.sensorClass == "leak" ? "detects a leak" : e.sensorClass == "smoke" ? "detects smoke" : "is triggered"), plain("clear", "clears"), offline]
        case .event(let e):
            if e.eventClass == "doorbell" { return [plain("rang", "rings")] }
            let presses = e.presses ?? []
            return [plain("rang", "is pressed")] + (presses.contains("double") ? [plain("double", "is double pressed")] : []) + (presses.contains("long") ? [plain("long", "is held")] : [])
        case .sensor, .thermostat:
            return [MatchOption(key: "above", label: "goes above", match: .init(is: "above", value: 25)), MatchOption(key: "below", label: "goes below", match: .init(is: "below", value: 18)), offline]
        default: return [offline]
        }
    }

    /// What a rule may tell a device to do; anything that opens the home is left out.
    static func commands(_ device: Device) -> [CommandOption] {
        var options: [CommandOption] = []
        func add(_ key: String, _ label: String, _ command: DeviceCommand, _ value: ValueRange? = nil) {
            if !device.isSensitive(command) { options.append(CommandOption(key: key, label: label, command: command, value: value)) }
        }
        switch device {
        case .light(let e):
            add("on", "Turn on", .power(true))
            add("off", "Turn off", .power(false))
            if e.dimmable { add("brightness", "Set brightness", .brightness(50), ValueRange(min: 1, max: 100, step: 1, unit: "%")) }
            if let range = e.temperatureRange { add("white", "Set white", .temperature(kelvin: ((range.min + range.max) / 2).rounded()), ValueRange(min: range.min, max: range.max, step: 100, unit: " K")) }
        case .switch:
            add("on", "Turn on", .power(true))
            add("off", "Turn off", .power(false))
        case .fan(let e):
            add("on", "Turn on", .power(true))
            add("off", "Turn off", .power(false))
            if e.adjustable { add("speed", "Set speed", .fanSpeed(50), ValueRange(min: 1, max: 100, step: 1, unit: "%")) }
        case .lock: add("lock", "Lock", .lock(true))
        case .cover(let e):
            add("close", "Close", .cover("close"))
            add("open", "Open", .cover("open"))
            if e.canSetPosition { add("position", "Set position", .coverPosition(50), ValueRange(min: 0, max: 100, step: 5, unit: "% open")) }
        case .thermostat(let e):
            for mode in e.modes { add("mode-\(mode)", mode == "off" ? "Turn off" : "Set to \(mode)", .thermostatMode(mode)) }
            add("target", "Set temperature", .targetTemperature(e.target ?? 21), ValueRange(min: e.min, max: e.max, step: e.step, unit: "°\(e.unit)"))
        case .scene: add("run", "Run", .activate)
        default: break
        }
        return options
    }

    static func key(_ options: [CommandOption], _ command: DeviceCommand?) -> String? {
        guard let command else { return options.first?.key }
        return options.first { $0.command == command || ($0.value != nil && $0.command.type == command.type) }?.key ?? options.first?.key
    }

    // MARK: Sentence

    private static let matchWords = [
        "on": "turns on", "off": "turns off", "open": "opens", "closed": "closes", "locked": "locks", "unlocked": "unlocks", "active": "is triggered", "clear": "clears",
        "rang": "rings", "double": "is double pressed", "long": "is held", "offline": "goes offline", "above": "goes above", "below": "goes below",
    ]
    private static let dayNames = ["Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays"]

    static func dayWords(_ days: [Int]) -> String {
        if days.isEmpty || days.count == 7 { return "every day" }
        let sorted = days.sorted()
        if sorted == [1, 2, 3, 4, 5] { return "on weekdays" }
        if sorted == [0, 6] { return "on weekends" }
        return "on " + sorted.map { dayNames[$0] }.joined(separator: ", ")
    }

    static func clockWords(_ text: String) -> String {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, let date = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date()) else { return text }
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func waitWords(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds) sec" : seconds < 3600 ? "\(Int((Double(seconds) / 60).rounded())) min" : "\(Int((Double(seconds) / 3600).rounded())) hr"
    }

    static func number(_ value: Double) -> String { Temperature.format(value) }

    static func actionWords(_ device: Device, _ command: DeviceCommand) -> String {
        switch command {
        case .power(let on): "turn \(on ? "on" : "off") \(device.name)"
        case .brightness(let value): "set \(device.name) to \(number(value))%"
        case .color: "change the colour of \(device.name)"
        case .temperature(let kelvin): "set \(device.name) to \(number(kelvin)) K white"
        case .fanSpeed(let value): "set \(device.name) to speed \(number(value))%"
        case .targetTemperature(let value): "set \(device.name) to \(number(value))°"
        case .thermostatMode(let mode): mode == "off" ? "turn off \(device.name)" : "set \(device.name) to \(mode)"
        case .lock(let locked): "\(locked ? "lock" : "unlock") \(device.name)"
        case .cover(let action): "\(action) \(device.name)"
        case .coverPosition(let value): "open \(device.name) to \(number(value))%"
        case .activate: "run \(device.name)"
        default: "control \(device.name)"
        }
    }

    /// When `rule` starts, as the opening of its summary: "At sunset every day", "When Front door unlocks".
    static func when(_ rule: Automation, devices: [Device]) -> String {
        let trigger = rule.trigger
        switch trigger.type {
        case "time":
            return "At \(clockWords(trigger.at ?? "07:00")) \(dayWords(trigger.days ?? []))"
        case "sun":
            let offset = trigger.offset ?? 0
            return (offset == 0 ? "At " : "\(abs(offset)) min \(offset < 0 ? "before" : "after") ").capitalizedFirst + "\(trigger.event ?? "sunset") \(dayWords(trigger.days ?? []))"
        default:
            let device = trigger.deviceId.flatMap { id in devices.first { $0.id == id } }
            let name = device?.name ?? "a device that is gone"
            let words = device.flatMap { matches($0).first { $0.key == trigger.match?.is }?.label } ?? matchWords[trigger.match?.is ?? ""] ?? "changes"
            let value = trigger.match?.value.map { " \(number($0))" } ?? ""
            let held = (trigger.forMinutes ?? 0) > 0 ? " and stays that way for \(trigger.forMinutes ?? 0) min" : ""
            return "When \(name) \(words)\(value)\(held)"
        }
    }

    /// A condition as a line under when a rule starts: "Only after dark", "Only while Front door is locked".
    static func conditionWords(_ condition: Automation.Condition, devices: [Device]) -> String {
        switch condition.type {
        case "sun": return condition.when == "day" ? "Only in daylight" : "Only after dark"
        case "time": return "Only between \(clockWords(condition.after ?? "22:00")) and \(clockWords(condition.before ?? "06:00"))"
        default:
            let name = devices.first { $0.id == condition.deviceId }?.name ?? "a device that is gone"
            let state = condition.match?.is ?? ""
            let value = condition.match?.value.map { " \(number($0))" } ?? ""
            return "Only while \(name) is \(["active": "triggered", "clear": "clear"][state] ?? state)\(value)"
        }
    }

    static func summary(_ rule: Automation, devices: [Device], scenes: [HearthScene]) -> String {
        let byId = Dictionary(devices.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let start = when(rule, devices: devices)
        let does = rule.actions.map { action -> String in
            switch action.type {
            case "scene": return "run \(scenes.first { $0.id == action.sceneId }?.name ?? "a scene")"
            case "notify": return "send \u{201C}\(action.title ?? "")\u{201D}"
            case "wait": return "wait \(waitWords(action.seconds ?? 60))"
            default:
                guard let device = action.deviceId.flatMap({ byId[$0] }), let command = action.command else { return "control a device that is gone" }
                return actionWords(device, command)
            }
        }
        return "\(start), \(does.joined(separator: ", then "))."
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension DeviceCommand {
    var type: String { (JSONValue(self)["type"]?.string) ?? "" }
}
