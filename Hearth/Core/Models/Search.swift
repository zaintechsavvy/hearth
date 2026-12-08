import Foundation

/// How search matches devices, shared by the search screen and the demo home's assistant.
enum Search {
    private static func fold(_ text: String) -> String { text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }

    static func terms(_ query: String) -> [String] { fold(query).split(whereSeparator: \.isWhitespace).map(String.init) }

    /// Every word appears in one of the fields, so "kitchen lamp" finds the lamp in the kitchen and "lights" finds a light.
    static func matches(_ fields: [String?], _ terms: [String]) -> Bool {
        let haystack = fold(fields.compactMap(\.self).joined(separator: " "))
        return terms.allSatisfy { term in
            haystack.contains(term) || (term.count > 3 && term.hasSuffix("s") && haystack.contains(String(term.dropLast(term.hasSuffix("es") ? 2 : 1))))
        }
    }

    static func kindWords(_ kind: String) -> String {
        ["binary_sensor": "sensor", "cover": "door garage blind", "media_player": "music speaker", "thermostat": "climate heat"][kind] ?? kind
    }

    /// The one quick thing the web's command menu does for a device, leaving anything that opens the home to its tile.
    static func action(_ device: Device) -> (label: String, command: DeviceCommand)? {
        guard device.available else { return nil }
        let result: (String, DeviceCommand)? = switch device {
        case .light, .switch, .fan: (device.isOn ? "Turn off" : "Turn on", .power(!device.isOn))
        case .lock(let e) where e.state != "locked": ("Lock", .lock(true))
        case .cover(let e) where e.state != "closed": ("Close", .cover("close"))
        case .scene: ("Run", .activate)
        case .lock, .cover, .thermostat, .binarySensor, .sensor, .event, .mediaPlayer, .person, .vacuum, .alarm, .todo, .other: nil
        }
        guard let result, !device.isSensitive(result.1) else { return nil }
        return result
    }
}
