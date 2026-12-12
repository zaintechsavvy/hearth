import Foundation

/// Questions Ask Hearth answers from the home's state without the model: the temperature, what the thermostat is set to,
/// and whether something is locked, open or on. Their answers, and the state handed to the model, name only what was asked about.
extension OnDeviceAssistant {
    private static let questionWords: Set<String> = ["what", "whats", "how", "hows", "is", "are", "which", "any"]
    private static let stopWords: Set<String> = ["what", "whats", "s", "how", "hows", "is", "are", "it", "the", "in", "of", "at", "my", "our", "a", "now", "right", "inside", "here", "set", "to", "there", "any", "all", "which"]
    private static let topics: [(words: Set<String>, kinds: Set<String>)] = [
        (["temperature", "temp", "warm", "hot", "cold", "heat", "heating", "cooling", "thermostat", "degrees"], ["thermostat", "sensor:temperature"]),
        (["humidity", "humid"], ["thermostat", "sensor:humidity"]),
        (["lock", "locks", "locked", "unlocked"], ["lock"]),
        (["door", "doors"], ["lock", "cover", "binary_sensor:door"]),
        (["window", "windows"], ["cover", "binary_sensor:window"]),
        (["garage", "blind", "blinds", "shade", "shades", "curtain", "curtains"], ["cover"]),
        (["light", "lights", "lamp", "lamps"], ["light"]),
        (["fan", "fans"], ["fan"]),
        (["motion"], ["binary_sensor:motion"]),
    ]

    func answer(_ words: [String]) -> String? {
        guard let first = words.first, Self.questionWords.contains(first) else { return nil }
        let line = words.joined(separator: " ")
        if let match = line.wholeMatch(of: /(?:are )?(?:any|which) (.+?) (?:are )?(on|open|unlocked)/) { return any(String(match.1), String(match.2)) }
        if let match = line.wholeMatch(of: /(?:is|are) (.+?) (locked|unlocked|open|closed|on|off)/) { return whether(String(match.1), String(match.2)) }
        guard words.contains(where: Self.topics[0].words.contains) else { return nil }
        return temperature(words)
    }

    /// The devices a question or a `getHomeState` filter is about: a kind such as temperature or locks, narrowed by a
    /// room or name, or any device the words name.
    func relevant(_ filter: String?) -> [Device] {
        let devices = (store.snapshot?.devices ?? []).filter { Self.listed.contains($0.kind) && $0.kind != "sensor" || Self.sensorClass($0) != nil }
        let terms = Search.terms(filter ?? "")
        let kinds = Set(Self.topics.filter { !$0.words.isDisjoint(with: terms) }.flatMap(\.kinds))
        let rest = terms.filter { term in !Self.stopWords.contains(term) && !Self.topics.contains { $0.words.contains(term) } }
        guard !kinds.isEmpty else { return terms.isEmpty ? devices : resolve(terms.joined(separator: " "), kinds: nil) }
        let pool = devices.filter { kinds.contains($0.kind) || kinds.contains("\($0.kind):\(Self.sensorClass($0) ?? "")") }
        guard !rest.isEmpty else { return pool }
        let named = pool.filter { device in rest.allSatisfy { term in (Search.terms(device.name) + Search.terms(device.room ?? "")).contains { $0.hasPrefix(term) } } }
        return named.isEmpty ? pool.filter { device in rest.contains { Search.terms(device.room ?? "").contains($0) } } : named
    }

    /// One device's state for the model, with a thermostat's reading and target.
    static func reading(_ device: Device) -> String {
        let room = device.room.map { " (\($0))" } ?? ""
        guard case .thermostat(let e) = device, device.available else { return "\(device.name)\(room): \(device.state.text)" }
        let now = e.current.map { "\(Temperature.format($0))° now" }
        let target = e.target.map { "set to \(Temperature.format($0))°" }
        return "\(device.name)\(room): \([device.state.text, now, target].compactMap(\.self).joined(separator: ", "))"
    }

    private static func sensorClass(_ device: Device) -> String? {
        switch device {
        case .sensor(let e) where ["temperature", "humidity"].contains(e.sensorClass): e.sensorClass
        case .binarySensor(let e): e.sensorClass
        default: nil
        }
    }

    private func temperature(_ words: [String]) -> String? {
        let sources = relevant(words.joined(separator: " ")).filter { $0.available }
        let thermostats = sources.compactMap { if case .thermostat(let e) = $0 { e } else { nil } }
        if words.contains("set") || words.contains("target") || words.contains("thermostat") && !words.contains("temperature") {
            guard let thermostat = thermostats.first else { return nil }
            guard thermostat.mode != "off", let target = thermostat.target else { return "The thermostat is off." }
            return "The thermostat is set to \(Temperature.format(target))°, on \(thermostat.mode.capitalized)."
        }
        let named = words.contains { word in sources.contains { Search.terms($0.room ?? "").contains(word) } }
        let thermostatReadings: [(room: String?, value: Double)] = thermostats.compactMap { e in e.current.map { (e.base.room, $0) } }
        let readings = !named && !thermostatReadings.isEmpty ? thermostatReadings : thermostatReadings
            + sources.compactMap { if case .sensor(let e) = $0, e.sensorClass == "temperature", let value = e.value { (e.base.room, value) } else { nil } }
        var seen = Set<String>()
        let rooms = readings.filter { seen.insert($0.room ?? "").inserted }.prefix(3)
        guard let first = rooms.first else { return nil }
        if rooms.count == 1 { return "It's \(Temperature.format(first.value))° \(first.room.map { "in the \($0.lowercased())" } ?? "inside")." }
        return "It's " + ListFormatter.localizedString(byJoining: rooms.map { "\(Temperature.format($0.value))° in the \(($0.room ?? "home").lowercased())" }) + "."
    }

    private func whether(_ target: String, _ word: String) -> String? {
        let devices = devices(target, word)
        guard !devices.isEmpty else { return nil }
        if devices.count == 1, let device = devices.first {
            guard device.available else { return "\(Self.the(device).capitalizedFirst) is not responding." }
            let yes = Self.holds(device, word) == ["locked", "open", "on"].contains(word)
            let state = !["on", "off"].contains(word) ? device.state.text.lowercased() : !device.isOn ? "off" : device.hasLevel ? "on at \(Int(device.level.rounded()))%" : "on"
            return "\(yes ? "Yes" : "No"), \(Self.the(device)) is \(state)."
        }
        let positive = word == "locked" ? "locked" : word == "unlocked" ? "unlocked" : ["open", "closed"].contains(word) ? "open" : "on"
        return any(devices, positive)
    }

    private func any(_ target: String, _ word: String) -> String? {
        let devices = devices(target, word)
        return devices.isEmpty ? nil : any(devices, word)
    }

    private func any(_ devices: [Device], _ word: String) -> String {
        let matching = devices.filter { $0.available && Self.holds($0, word) }
        guard !matching.isEmpty else { return "No, none are \(word)." }
        if matching.count == devices.count { return devices.count == 2 ? "Yes, both are \(word)." : "Yes, all \(devices.count) are \(word)." }
        let names = ListFormatter.localizedString(byJoining: matching.map(\.name))
        return "\(names) \(matching.count == 1 ? "is" : "are") \(word)."
    }

    private func devices(_ target: String, _ word: String) -> [Device] {
        let kinds: Set<String> = switch word {
        case "locked", "unlocked": ["lock"]
        case "open", "closed": ["lock", "cover", "binary_sensor"]
        default: ["light", "switch", "fan"]
        }
        let bare = target.replacing(/^(?:all |every )?(?:the |my |our )/, with: "")
        return resolve(bare, kinds: kinds).filter { device in
            if case .binarySensor(let e) = device { ["door", "window", "garage_door", "opening"].contains(e.sensorClass) } else { true }
        }
    }

    private static func holds(_ device: Device, _ word: String) -> Bool {
        switch (device, word) {
        case (.lock(let e), "locked"), (.lock(let e), "closed"): e.state == "locked"
        case (.lock(let e), _): e.state != "locked"
        case (.cover(let e), "closed"): e.state == "closed"
        case (.cover(let e), _): e.state != "closed"
        case (.binarySensor(let e), "closed"): !e.active
        case (.binarySensor(let e), _): e.active
        case (_, "off"): !device.isOn
        default: device.isOn
        }
    }

    private static func the(_ device: Device) -> String { "the \(device.name.lowercased())" }
}
