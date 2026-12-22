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
        (["music", "song", "playing", "speaker", "speakers"], ["media_player"]),
        (["motion"], ["binary_sensor:motion"]),
    ]

    private static let anything: Set<String> = ["anything", "something", "everything", "stuff", "things", "any", "all", "devices"]
    private static let overall: Set<String> = anything.union(["home", "house", "status", "state", "whole", "overview", "summary", "on", "off", "open", "what", "s", "is", "the", "my", "our", "going", "happening", "still", "currently", "right", "now", "left", "in", "there"])

    /// A `getHomeState` filter that names nothing in particular, such as "anything on" or "the home".
    static func general(_ filter: String) -> Bool { Search.terms(String(filter.map { $0.isLetter ? $0 : " " })).allSatisfy(overall.contains) }

    func answer(_ words: [String]) -> String? {
        guard let first = words.first, Self.questionWords.contains(first) else { return nil }
        let line = words.joined(separator: " ")
        if line.wholeMatch(of: Pattern.nowPlaying) != nil { return nowPlaying() }
        if let sun = sun(words) { return sun }
        if let match = line.wholeMatch(of: Pattern.whatIsOn) { return whether("anything", String(match.1)) }
        if let match = line.wholeMatch(of: Pattern.whichAreOn) { return whether(String(match.1), String(match.2)) }
        if let match = line.wholeMatch(of: Pattern.isItInState) { return whether(String(match.1), String(match.2)) }
        guard words.contains(where: Self.topics[0].words.contains) else { return nil }
        return temperature(words)
    }

    /// The devices a question or a `getHomeState` filter is about: a kind such as temperature or locks, narrowed by a
    /// room or name, or any device the words name.
    func relevant(_ filter: String?) -> [Device] {
        if let parts = filter?.split(separator: Pattern.listSeparator).map(String.init), parts.count > 1 {
            var seen = Set<String>()
            return parts.flatMap { relevant($0) }.filter { seen.insert($0.id).inserted }
        }
        let devices = catalog.devices.filter { Self.listed.contains($0.kind) && $0.kind != "sensor" || Self.sensorClass($0) != nil }
        let terms = Search.terms(filter ?? "")
        let kinds = Set(Self.topics.filter { !$0.words.isDisjoint(with: terms) }.flatMap(\.kinds))
        let rest = terms.filter { term in !Self.stopWords.contains(term) && !Self.topics.contains { $0.words.contains(term) } }
        guard !kinds.isEmpty else { return terms.isEmpty ? devices : resolve(terms.joined(separator: " "), kinds: nil) }
        let pool = devices.filter { kinds.contains($0.kind) || kinds.contains("\($0.kind):\(Self.sensorClass($0) ?? "")") }
        guard !rest.isEmpty else { return pool }
        let catalog = catalog
        let named = pool.filter { device in
            let known = catalog.names(device).flatMap(Search.terms) + Search.terms(device.room ?? "")
            return rest.allSatisfy { term in known.contains { $0.hasPrefix(term) || Self.similarity(term, $0) >= 0.7 } }
        }
        return named.isEmpty ? pool.filter { device in rest.contains { Search.terms(device.room ?? "").contains($0) } } : named
    }

    /// One device's state for the model, with a thermostat's reading and target, or a speaker's song and volume.
    static func reading(_ device: Device) -> String {
        let room = device.room.map { " (\($0))" } ?? ""
        if case .mediaPlayer(let player) = device, device.available {
            let song = player.title.map { title in "\(title)\(player.artist.map { " by \($0)" } ?? "")" }
            let state = player.playing ? "playing" : player.state == "paused" ? "paused" : "not playing"
            return "\(device.name)\(room): \([state, song, player.volume.map { "volume \(Int($0))%" }].compactMap(\.self).joined(separator: ", "))"
        }
        guard case .thermostat(let e) = device, device.available else { return "\(device.name)\(room): \(device.state.text)" }
        let now = e.current.map { "\(Temperature.format($0))° now" }
        let target = e.target.map { "set to \(Temperature.format($0))°" }
        let humidity = e.humidity.map { "\(Int($0))% humidity" }
        return "\(device.name)\(room): \([device.state.text, now, target, humidity].compactMap(\.self).joined(separator: ", "))"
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
        if Search.terms(target).allSatisfy(Self.anything.contains) { return everything(devices, word) }
        return devices.count == 1 ? devices.first.map { single($0, word) } : any(devices, word)
    }

    /// What is on, for a question the model answered without looking.
    func glance() -> String {
        let on = catalog.devices.filter { ["light", "switch", "fan"].contains($0.kind) && $0.available && $0.isOn }
        guard !on.isEmpty else { return "Everything is off." }
        focus(on)
        return "\(Self.list(on.map(\.name))) \(on.count == 1 ? "is" : "are") on."
    }

    private static func list(_ names: [String]) -> String {
        ListFormatter.localizedString(byJoining: names.count > 5 ? Array(names.prefix(4)) + ["\(names.count - 4) more"] : names)
    }

    /// "Is anything on?": what is, by name, or that nothing is.
    private func everything(_ devices: [Device], _ word: String) -> String {
        let found = devices.filter { $0.available && Self.holds($0, word) && !(word == "open" && $0.kind == "lock") }
        let matching = found.map(\.name)
        guard !matching.isEmpty else { return word == "on" ? "No, everything is off." : "No, nothing is \(word)." }
        focus(found)
        return "\(Self.list(matching)) \(matching.count == 1 ? "is" : "are") \(word)."
    }

    /// "When is sunset?", from the times the server works out for the home's location.
    private func sun(_ words: [String]) -> String? {
        let setting = words.contains("sunset") || words.contains("sun") && words.contains { $0.hasPrefix("set") || $0 == "down" }
        let rising = words.contains("sunrise") || words.contains("sun") && words.contains { $0.hasPrefix("ris") || $0 == "up" || $0 == "rise" }
        guard setting || rising, let times = store.snapshot?.sun, let date = ISO8601.parse(setting ? times.sunset : times.sunrise) else { return nil }
        let time = date.formatted(date: .omitted, time: .shortened)
        return setting ? "Sunset is at \(time)." : "Sunrise is at \(time)."
    }

    /// "What's playing?": each speaker's song, or that nothing plays.
    private func nowPlaying() -> String {
        let playing = catalog.devices.compactMap { if case .mediaPlayer(let player) = $0, player.available, player.playing { player } else { nil } }
        guard !playing.isEmpty else { return "Nothing is playing right now." }
        return playing.map { player in
            let song = player.title.map { title in "\(title)\(player.artist.map { " by \($0)" } ?? "")" } ?? "Something"
            return playing.count == 1 ? "\(song) is playing." : "\(song) is playing on \(Self.the(.mediaPlayer(player)))."
        }.joined(separator: " ")
    }

    /// The home at a glance for the model: what is on, open, unlocked or playing, and each thermostat.
    func overview() -> String {
        let devices = catalog.devices.filter(\.available)
        func names(_ kinds: Set<String>, _ word: String) -> [String] {
            devices.filter { device in
                guard kinds.contains(device.kind), Self.holds(device, word) else { return false }
                if case .binarySensor(let e) = device { return ["door", "window", "garage_door", "opening"].contains(e.sensorClass) }
                return true
            }.map(\.name)
        }
        let on = names(["light", "switch", "fan"], "on"), open = names(["cover", "binary_sensor"], "open"), unlocked = names(["lock"], "unlocked")
        var lines = [on.isEmpty ? "Nothing is switched on." : "On: \(on.prefix(20).joined(separator: ", "))\(on.count > 20 ? ", and \(on.count - 20) more" : "")."]
        lines.append(open.isEmpty ? "Nothing is open." : "Open: \(open.joined(separator: ", ")).")
        if !unlocked.isEmpty { lines.append("Unlocked: \(unlocked.joined(separator: ", ")).") }
        lines += devices.filter { $0.kind == "thermostat" || $0.kind == "media_player" && $0.state.active }.map(Self.reading)
        return lines.joined(separator: "\n")
    }

    /// "Yes, the garage door is closed." or "No, the garage door is open.": yes when the device is in the state asked about.
    private func single(_ device: Device, _ word: String) -> String {
        guard device.available else { return "\(Self.the(device).capitalizedFirst) is not responding." }
        let state = !["on", "off"].contains(word) ? device.state.text.lowercased() : !device.isOn ? "off" : device.hasLevel ? "on at \(Int(device.level.rounded()))%" : "on"
        return "\(Self.holds(device, word) ? "Yes" : "No"), \(Self.the(device)) is \(state)."
    }

    private func any(_ devices: [Device], _ word: String) -> String {
        let matching = devices.filter { $0.available && Self.holds($0, word) }
        guard !matching.isEmpty else { return "No, none are \(word)." }
        focus(matching)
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
        let bare = target.replacing(Pattern.leadingArticle, with: "")
        let terms = Search.terms(bare)
        let topical = terms.contains { term in Self.topics.contains { $0.words.contains(term) } }
        let named = terms.allSatisfy(Self.anything.contains) ? catalog.devices.filter { kinds.contains($0.kind) } : resolve(bare, kinds: kinds)
        let found = named.isEmpty && topical ? relevant(bare).filter { kinds.contains($0.kind) } : named
        return found.filter { device in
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

    /// "the garage door", but "Zain's standing fan" as it is named.
    static func the(_ device: Device) -> String {
        device.name.contains(Pattern.possessive) ? device.name : "the \(device.name.lowercased())"
    }
}

/// Built once: a regex literal is parsed again every time it is evaluated. A `Regex` is not `Sendable`, so these stay on the main actor.
@MainActor private enum Pattern {
    static let nowPlaying = /what(?: s| is)?(?: (?:music|song))? (?:playing|on the speakers?)(?: .+)?|what (?:song|music) is (?:this|that|on|playing)(?: .+)?/
    static let whatIsOn = /what(?: s| is)? (on|open|unlocked)(?: right now| now)?/
    static let whichAreOn = /(?:are )?(?:any|which|what) (.+?) (?:are |is )?(on|open|unlocked)(?: right now| now)?/
    static let isItInState = /(?:is|are) (.+?) (locked|unlocked|open|closed|on|off)/
    static let listSeparator = #/,| and /#
    static let leadingArticle = /^(?:all |every )?(?:the |my |our )/
    static let possessive = /['’]s\b/
}
