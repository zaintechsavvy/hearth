import Foundation

/// Ports `KIND_INFO`: what each tile type is called and looks like before it shows anything of its own.
enum KindInfo {
    static let all: [String: (label: String, icon: String, color: String)] = [
        "light": ("Light", "lightbulb", "amber"), "switch": ("Switch", "plug", "green"), "fan": ("Fan", "fan", "teal"),
        "thermostat": ("Thermostat", "thermometer", "orange"), "lock": ("Lock", "lock", "blue"), "cover": ("Garage door or blind", "garage", "graphite"),
        "binary_sensor": ("Door or motion sensor", "door-closed", "orange"), "leak": ("Leak sensor", "droplets", "blue"), "sensor": ("Reading", "gauge", "teal"),
        "camera": ("Camera", "camera", "graphite"), "event": ("Doorbell", "bell-ring", "rose"), "scene": ("Scene", "clapperboard", "violet"),
        "person": ("Person", "user", "blue"), "vacuum": ("Robot vacuum", "circle-dot", "teal"), "alarm": ("Alarm", "siren", "rose"),
        "todo": ("Shopping list", "shopping-cart", "green"), "energy": ("Energy", "zap", "amber"), "people": ("Who's home", "users", "blue"),
        "activity": ("Activity", "activity", "graphite"), "appliances": ("Laundry and dishes", "washing-machine", "blue"), "announce": ("Announce", "megaphone", "violet"),
        "departures": ("Departures", "bus", "green"), "media_player": ("Music", "music", "rose"), "weather": ("Weather", "sun", "blue"),
        "calendar": ("Calendar", "calendar", "rose"), "reminders": ("Reminders", "list-checks", "amber"), "clock": ("Clock", "clock", "graphite"),
        "bins": ("Bin day", "recycle", "green"), "medications": ("Medications", "pill", "rose"), "countdown": ("Countdown", "hourglass", "violet"),
        "notes": ("Note board", "sticky-note", "amber"), "wifi": ("Guest Wi-Fi", "wifi", "blue"), "timers": ("Timers", "timer", "orange"),
        "plants": ("Plants", "sprout", "green"), "packages": ("Packages", "package", "amber"),
    ]

    static func label(_ kind: String) -> String { all[kind]?.label ?? kind.replacingOccurrences(of: "_", with: " ").capitalized }
}
