import Foundation

/// The home's devices as Ask Hearth names them: one per physical device, under the name its tile shows. An Apple Home
/// accessory and its Home Assistant twin, found by the tile or by the same name from the other source, are one device:
/// the tile's, or its twin while the tile's own does not respond.
struct AssistantCatalog {
    let devices: [Device]
    private let kept: [String: String]
    private let aliases: [String: [String]]

    init(_ snapshot: HomeSnapshot?) {
        guard let snapshot else { devices = []; kept = [:]; aliases = [:]; return }
        var labels: [String: String] = [:]
        var tiled = Set<String>()
        var kept: [String: String] = [:]
        for tile in snapshot.pages.flatMap(\.layout) {
            guard let link = tile.link, let device = snapshot.device(link) else { continue }
            tiled.insert(link)
            if let label = tile.label?.trimmingCharacters(in: .whitespaces), !label.isEmpty, labels[link] == nil { labels[link] = label }
            let picked = tile.options?.text("twin")
            guard let id = picked == nil ? snapshot.twins?[tile.id] : picked.flatMap({ $0.isEmpty ? nil : $0 }), id != link, let twin = snapshot.device(id) else { continue }
            let (keep, drop) = !device.available && twin.available ? (id, link) : (link, id)
            kept[drop] = keep
            labels[keep] = labels[keep] ?? labels[link] ?? device.name
            tiled.insert(keep)
        }
        let named = snapshot.devices.filter { kept[$0.id] == nil }.map { device in labels[device.id].map { device.named($0) } ?? device }
        for group in Dictionary(grouping: named, by: { Self.key($0) }).values where group.count > 1 && Set(group.map(\.isHomeKit)).count > 1 {
            let keep = group.first { tiled.contains($0.id) && $0.available } ?? group.first { tiled.contains($0.id) } ?? group.first(where: \.available) ?? group[0]
            for device in group where device.id != keep.id { kept[device.id] = keep.id }
        }
        devices = named.filter { kept[$0.id] == nil }
        self.kept = kept
        var aliases: [String: [String]] = [:]
        for device in snapshot.devices {
            let id = kept[device.id] ?? device.id
            if let shown = devices.first(where: { $0.id == id }), shown.name != device.name, !(aliases[id] ?? []).contains(device.name) { aliases[id, default: []].append(device.name) }
        }
        self.aliases = aliases
    }

    /// Every name a device answers to: the one shown, then its own and its twin's where the tile renames it.
    func names(_ device: Device) -> [String] { [device.name] + (aliases[device.id] ?? []) }

    /// A device by its own id or its hidden twin's.
    func device(_ id: String?) -> Device? {
        guard let id else { return nil }
        let target = kept[id] ?? id
        return devices.first { $0.id == target }
    }

    private static func key(_ device: Device) -> String {
        let family = ["light", "switch", "fan"].contains(device.kind) ? "power" : device.kind
        return "\(family)|\(Search.terms(device.name).joined(separator: " "))"
    }

    /// How to tell `devices` apart when asking which one was meant: their names, with the room where two share a name;
    /// nil when nothing tells them apart, so either will do.
    static func labels(_ devices: [Device]) -> [String]? {
        func folded(_ text: String) -> String { Search.terms(text).joined(separator: " ") }
        let names = devices.map(\.name)
        let counts = Dictionary(names.map { (folded($0), 1) }, uniquingKeysWith: +)
        let labels = devices.map { device in
            counts[folded(device.name)] == 1 ? device.name : device.room.map { "\(device.name) in the \($0.lowercased())" } ?? device.name
        }
        return Set(labels.map(folded)).count == labels.count ? labels : nil
    }

    private static let all: Set<String> = ["both", "all", "every", "each"]
    private static let either: Set<String> = ["either", "any", "whichever", "pick", "choose", "random", "whatever", "matter", "care", "yes", "yeah", "sure", "ok", "okay"]
    private static let ordinals: [String: Int] = ["first": 0, "1": 0, "1st": 0, "top": 0, "second": 1, "2": 1, "2nd": 1, "third": 2, "3": 2, "3rd": 2, "fourth": 3, "4": 3, "4th": 3]
    private static let filler: Set<String> = [
        "the", "one", "ones", "please", "just", "i", "ll", "take", "mean", "meant", "want", "in", "at", "s", "of", "them", "that", "a", "do", "go", "with", "for",
        "me", "you", "it", "can", "is", "fine", "really", "doesn", "don", "t", "um", "uh", "now",
    ]
    private static let verbs: Set<String> = ["turn", "switch", "set", "dim", "brighten", "lock", "unlock", "open", "close", "play", "pause", "resume", "run", "start", "stop", "on", "off", "up", "down"]

    /// Which of `options` an answer to "which one" picks: all of them for "both", the first for "pick one" or "either",
    /// one by its place in the question ("the second"), or the one whose name or room the answer names; nil when it
    /// picks none, such as a new request that names something else.
    static func choose(_ answer: String, from options: [Device]) -> [Device]? {
        let words = Search.terms(String(answer.map { $0.isLetter || $0.isNumber ? $0 : " " }))
        guard !options.isEmpty, !words.isEmpty, words.count <= 8 else { return nil }
        let rest = words.filter { !filler.contains($0) && !either.contains($0) && !all.contains($0) && !verbs.contains($0) && ordinals[$0] == nil && $0 != "last" && $0 != "bottom" }
        let named = rest.isEmpty ? options : options.filter { device in
            let known = Search.terms(device.name + " " + (device.room ?? "") + " " + device.kind)
            return rest.allSatisfy { word in known.contains { $0 == word || OnDeviceAssistant.similarity(word, $0) >= 0.8 } }
        }
        guard !named.isEmpty else { return nil }
        if words.contains(where: all.contains) { return named }
        if words.contains("last") || words.contains("bottom") { return [named[named.count - 1]] }
        if let index = words.compactMap({ ordinals[$0] }).first { return named.indices.contains(index) ? [named[index]] : nil }
        if !rest.isEmpty, named.count == 1 { return named }
        if rest.isEmpty, words.contains(where: either.contains) { return [options[0]] }
        return nil
    }
}
