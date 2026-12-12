import Foundation

/// Ports `conditions.ts`: the states a tile's Show when can ask of a device, and whether it holds now.
enum TileConditions {
    static let screens: [(value: String, label: String)] = [("phone", "iPhone"), ("tablet", "iPad"), ("wall", "Wall tablet")]
    static let words = ["on": "On", "off": "Off", "open": "Open", "closed": "Closed", "locked": "Locked", "unlocked": "Unlocked", "above": "Above", "below": "Below"]
    private static let openings: Set<String> = ["door", "window", "garage", "opening"]

    static func states(_ device: Device) -> [String] {
        switch device {
        case .light, .switch, .fan, .mediaPlayer: ["on", "off"]
        case .binarySensor(let e): openings.contains(e.sensorClass) ? ["open", "closed"] : ["on", "off"]
        case .cover: ["open", "closed"]
        case .lock: ["locked", "unlocked"]
        case .sensor, .thermostat: ["above", "below"]
        default: []
        }
    }

    /// A device that is offline is in no state.
    static func holds(_ device: Device, _ state: String, _ value: Double?) -> Bool {
        guard device.available else { return false }
        let on = state == "on" || state == "open"
        switch device {
        case .light, .switch, .fan: return (state == "on" || state == "off") && device.isOn == on
        case .mediaPlayer(let e): return (state == "on" || state == "off") && (e.state == "playing") == on
        case .binarySensor(let e): return states(device).contains(state) && e.active == on
        case .cover(let e): return state == "open" ? e.state != "closed" && e.state != "unknown" : state == "closed" && e.state == "closed"
        case .lock(let e): return state == "locked" ? e.state == "locked" : state == "unlocked" && (e.state == "unlocked" || e.state == "open")
        case .sensor, .thermostat:
            let reading: Double? = if case .sensor(let e) = device { e.value } else if case .thermostat(let e) = device { e.current } else { nil }
            guard let reading, let value else { return false }
            return state == "above" ? reading > value : state == "below" && reading < value
        default: return false
        }
    }

    static func shown(_ when: TileWhen?, in snapshot: HomeSnapshot, screen: String) -> Bool {
        if let wanted = when?.screen, wanted != screen { return false }
        guard let rule = when?.device else { return true }
        guard let device = snapshot.device(rule.id) else { return false }
        return holds(device, rule.state, rule.value)
    }

    static func hidden(_ tiles: [Tile], in snapshot: HomeSnapshot, screen: String) -> Set<String> {
        Set(tiles.filter { !shown($0.when, in: snapshot, screen: screen) }.map(\.id))
    }
}
