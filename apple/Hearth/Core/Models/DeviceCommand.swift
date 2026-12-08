import Foundation

/// The commands the app sends, encoded as the server's `DeviceCommand` JSON.
enum DeviceCommand: Codable, Hashable, Sendable {
    case power(Bool)
    case brightness(Double)
    case color(hue: Double, saturation: Double)
    case temperature(kelvin: Double)
    case fanSpeed(Double)
    case targetTemperature(Double)
    case thermostatMode(String)
    case thermostatPreset(String)
    case thermostatFan(String)
    case lock(Bool)
    case cover(String)
    case coverPosition(Double)
    case activate
    case media(MediaCommand)

    private enum Key: String, CodingKey { case type, on, value, hue, saturation, kelvin, mode, preset, locked, action }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        switch try c.decode(String.self, forKey: .type) {
        case "power": self = .power(try c.decode(Bool.self, forKey: .on))
        case "brightness": self = .brightness(try c.decode(Double.self, forKey: .value))
        case "color": self = .color(hue: try c.decode(Double.self, forKey: .hue), saturation: try c.decode(Double.self, forKey: .saturation))
        case "temperature": self = .temperature(kelvin: try c.decode(Double.self, forKey: .kelvin))
        case "fanSpeed": self = .fanSpeed(try c.decode(Double.self, forKey: .value))
        case "targetTemperature": self = .targetTemperature(try c.decode(Double.self, forKey: .value))
        case "thermostatMode": self = .thermostatMode(try c.decode(String.self, forKey: .mode))
        case "thermostatPreset": self = .thermostatPreset(try c.decode(String.self, forKey: .preset))
        case "thermostatFan": self = .thermostatFan(try c.decode(String.self, forKey: .mode))
        case "lock": self = .lock(try c.decode(Bool.self, forKey: .locked))
        case "cover": self = .cover(try c.decode(String.self, forKey: .action))
        case "coverPosition": self = .coverPosition(try c.decode(Double.self, forKey: .value))
        case "activate": self = .activate
        case let type where MediaCommand.types.contains(type): self = .media(try MediaCommand(from: decoder))
        case let type: throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unsupported command \(type)")
        }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .power(let on): try c.encode("power", forKey: .type); try c.encode(on, forKey: .on)
        case .brightness(let value): try c.encode("brightness", forKey: .type); try c.encode(value.rounded(), forKey: .value)
        case .color(let hue, let saturation): try c.encode("color", forKey: .type); try c.encode(hue, forKey: .hue); try c.encode(saturation, forKey: .saturation)
        case .temperature(let kelvin): try c.encode("temperature", forKey: .type); try c.encode(kelvin.rounded(), forKey: .kelvin)
        case .fanSpeed(let value): try c.encode("fanSpeed", forKey: .type); try c.encode(value.rounded(), forKey: .value)
        case .targetTemperature(let value): try c.encode("targetTemperature", forKey: .type); try c.encode(value, forKey: .value)
        case .thermostatMode(let mode): try c.encode("thermostatMode", forKey: .type); try c.encode(mode, forKey: .mode)
        case .thermostatPreset(let preset): try c.encode("thermostatPreset", forKey: .type); try c.encode(preset, forKey: .preset)
        case .thermostatFan(let mode): try c.encode("thermostatFan", forKey: .type); try c.encode(mode, forKey: .mode)
        case .lock(let locked): try c.encode("lock", forKey: .type); try c.encode(locked, forKey: .locked)
        case .cover(let action): try c.encode("cover", forKey: .type); try c.encode(action, forKey: .action)
        case .coverPosition(let value): try c.encode("coverPosition", forKey: .type); try c.encode(value.rounded(), forKey: .value)
        case .activate: try c.encode("activate", forKey: .type)
        case .media(let command): try command.encode(to: encoder)
        }
    }
}

private func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double { min(high, max(low, value)) }

extension Device {
    /// The state a command should produce, as the server's `applyCommand` does, for optimistic updates and the demo home.
    func applying(_ command: DeviceCommand) -> Device {
        switch (self, command) {
        case (.light(var e), .power(let on)): e.on = on; return .light(e)
        case (.switch(var e), .power(let on)): e.on = on; return .switch(e)
        case (.fan(var e), .power(let on)):
            e.on = on
            if on && e.speed == 0 { e.speed = 100 }
            return .fan(e)
        case (.thermostat(var e), .power(let on)):
            e.mode = on ? e.modes.first { $0 != "off" } ?? "heat" : "off"
            return .thermostat(e)
        case (.light(var e), .brightness(let value)): e.brightness = value; e.on = value > 0; return .light(e)
        case (.light(var e), .color(let hue, let saturation)):
            e.on = true; e.color = HueSaturation(hue: hue, saturation: saturation); e.colorMode = "color"
            return .light(e)
        case (.light(var e), .temperature(let kelvin)):
            guard let range = e.temperatureRange else { return self }
            e.on = true; e.temperature = clamp(kelvin, range.min, range.max); e.colorMode = "white"
            return .light(e)
        case (.fan(var e), .fanSpeed(let value)): e.speed = value; e.on = value > 0; return .fan(e)
        case (.thermostat(var e), .targetTemperature(let value)): e.target = clamp(value, e.min, e.max); return .thermostat(e)
        case (.thermostat(var e), .thermostatMode(let mode)): e.mode = mode; return .thermostat(e)
        case (.thermostat(var e), .thermostatPreset(let preset)): e.preset = preset; return .thermostat(e)
        case (.thermostat(var e), .thermostatFan(let mode)): e.fanMode = mode; return .thermostat(e)
        case (.lock(var e), .lock(let locked)): e.state = locked ? "locked" : "unlocked"; return .lock(e)
        case (.cover(var e), .cover(let action)):
            e.state = action == "open" ? "opening" : action == "close" ? "closing" : "stopped"
            return .cover(e)
        case (.cover(var e), .coverPosition(let value)):
            e.position = clamp(value, 0, 100); e.state = value == 0 ? "closed" : "open"
            return .cover(e)
        case (.mediaPlayer(let e), .media(let command)): return .mediaPlayer(e.applying(command))
        default: return self
        }
    }

    /// Changes that open the home, which a person confirms: unlocking, and opening a garage door, door, or gate.
    func isSensitive(_ command: DeviceCommand) -> Bool {
        switch (self, command) {
        case (_, .lock(let locked)): !locked
        case (.cover(let e), .cover("open")): ["garage", "door", "gate"].contains(e.coverClass)
        case (.cover(let e), .coverPosition(let value)): ["garage", "door", "gate"].contains(e.coverClass) && value > 0
        default: false
        }
    }
}
