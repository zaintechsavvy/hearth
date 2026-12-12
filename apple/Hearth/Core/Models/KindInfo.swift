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
        "activity": ("Activity", "activity", "graphite"), "health": ("Device health", "battery", "green"), "appliances": ("Laundry and dishes", "washing-machine", "blue"), "announce": ("Announce", "megaphone", "violet"),
        "departures": ("Departures", "bus", "green"), "media_player": ("Music", "music", "rose"), "weather": ("Weather", "sun", "blue"),
        "calendar": ("Calendar", "calendar", "rose"), "reminders": ("Reminders", "list-checks", "amber"), "clock": ("Clock", "clock", "graphite"),
        "bins": ("Bin day", "recycle", "green"), "medications": ("Medications", "pill", "rose"), "countdown": ("Countdown", "hourglass", "violet"),
        "notes": ("Note board", "sticky-note", "amber"), "wifi": ("Guest Wi-Fi", "wifi", "blue"), "timers": ("Timers", "timer", "orange"),
        "plants": ("Plants", "sprout", "green"), "packages": ("Packages", "package", "amber"),
    ]

    /// Ports `KIND_INFO.description`: what a tile of each type is for, as the add gallery says it.
    static let notes: [String: String] = [
        "light": "Switch and dim a light", "switch": "A plug or anything with on and off", "fan": "On, off, and speed",
        "thermostat": "Temperature and mode", "lock": "A front door or gate lock", "cover": "Garage doors, gates, blinds, and shades",
        "binary_sensor": "Open and closed, motion, leaks, smoke", "leak": "Dry or wet, with an alarm the moment water shows up",
        "sensor": "Temperature, humidity, battery, and more", "camera": "A live view", "event": "When it last rang, with an alert",
        "scene": "Set several things at once", "person": "Whether someone is home", "vacuum": "Start, pause, and send it home",
        "alarm": "Arm and disarm, with a keypad", "todo": "A Home Assistant list everyone can add to",
        "energy": "Power now, today's use and cost, and what is drawing it", "people": "Everyone, home or away",
        "activity": "The latest changes at home, and who made them", "health": "Devices offline and batteries running low", "appliances": "Washer, dryer, or dishwasher running, and when it is done",
        "announce": "Type a message and your speakers say it", "departures": "The next buses and trains from stops near home",
        "media_player": "What is playing, and where", "weather": "Now and the days ahead for any city",
        "calendar": "What is coming up, from Google Calendar or any iCal feed", "reminders": "A short list to check off",
        "clock": "Time and date", "bins": "Countdown to trash and recycling pickup", "medications": "Today's doses, with a tap to mark them taken",
        "countdown": "Days until a trip, birthday, or big day", "notes": "Sticky notes for everyone at home",
        "wifi": "Network name, password, and a QR code to join", "timers": "Kitchen timers every screen hears",
        "plants": "Who needs water, and when", "packages": "Deliveries on the way, and a nudge to collect them",
    ]

    /// Ports `GALLERY_SECTIONS`: the add gallery's groups, devices first.
    static let gallery: [(title: String, kinds: [String])] = [
        ("Devices", ["light", "switch", "fan", "thermostat", "lock", "cover", "camera", "media_player", "alarm", "vacuum", "todo", "person", "event", "binary_sensor", "leak", "sensor", "scene"]),
        ("At a glance", ["energy", "people", "activity", "health"]),
        ("Everyday", ["weather", "calendar", "clock", "departures", "countdown", "timers"]),
        ("Household", ["appliances", "announce", "bins", "packages", "medications", "reminders", "notes", "plants", "wifi"]),
    ]

    /// Ports `COMPATIBLE`: the device kinds a tile of this type can show.
    static func devices(for kind: String) -> [String] {
        ["light": ["light", "switch"], "switch": ["switch", "light"], "fan": ["fan", "switch"], "event": ["event", "binary_sensor"], "leak": ["binary_sensor"]][kind] ?? [kind]
    }

    static func label(_ kind: String) -> String { all[kind]?.label ?? kind.replacingOccurrences(of: "_", with: " ").capitalized }
}
