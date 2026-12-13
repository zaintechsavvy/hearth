import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(.sRGB, red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255, blue: Double(value & 0xff) / 255)
    }

    /// The tile presets from `tile.module.css`, which carry a device's state when it is on.
    static func tile(_ name: String?) -> Color {
        switch name {
        case "orange": Color(hex: "#ee8a3c")
        case "rose": Color(hex: "#e5546e")
        case "violet": Color(hex: "#8e62e0")
        case "blue": Color(hex: "#3c8ae0")
        case "teal": Color(hex: "#3bb5b5")
        case "green": Color(hex: "#4db560")
        case "graphite": Color(hex: "#44474d")
        default: Color(hex: "#f0be45")
        }
    }

    static let warm = Color(hex: "#f08a3c")
    static let cool = Color(hex: "#4d9de0")
    static let onInk = Color(hex: "#2a2a2c")

    /// This colour darkened with its hue kept, scaling it in linear light so its relative luminance is at most `luminance`.
    func deepened(to luminance: Float) -> Color {
        let color = resolve(in: EnvironmentValues())
        let current = 0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
        guard current > luminance else { return self }
        let scale = luminance / current
        return Color(Color.Resolved(colorSpace: .sRGBLinear, red: color.linearRed * scale, green: color.linearGreen * scale, blue: color.linearBlue * scale, opacity: color.opacity))
    }

    /// This colour with a yellow's hue drawn toward amber and its saturation raised, so it deepens to gold rather than olive.
    func ambered() -> Color {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(self).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha), (25.0 / 360 ... 70.0 / 360).contains(hue) else { return self }
        return Color(hue: 30.0 / 360 + (hue - 30.0 / 360) * 0.25, saturation: max(saturation, 0.85), brightness: brightness, opacity: alpha)
    }

    /// A coloured light's glow from its hue and saturation.
    static func light(_ color: HueSaturation?) -> Color? {
        guard let color else { return nil }
        return Color(hue: color.hue / 360, saturation: min(1, color.saturation / 100) * 0.75, brightness: 1)
    }
}

/// The 8-point spacing scale, with 4 for hairline gaps.
enum Space {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 48

    /// The screen's side margin: 16 on a narrow window, 24 on a wide one.
    static func margin(_ width: CGFloat) -> CGFloat { width > 600 ? l : m }
}

/// Corner radii. Anything nested in a card is concentric with it: the card's radius less the padding between them.
enum Radius {
    static let card: CGFloat = 26
    static let large: CGFloat = 32
    static let field: CGFloat = 14
    static let small: CGFloat = 10

    static func inside(_ outer: CGFloat = card, padding: CGFloat) -> CGFloat { max(4, outer - padding) }
    static func card(_ radius: CGFloat = card) -> RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }
}

/// The app's motion: one spring for layout, a quicker one for selection, a fade for things appearing, and a gentle ease for a
/// screen's first content. Each turns into a short fade under Reduce Motion.
enum Motion {
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.9)
    static let snappy = Animation.snappy(duration: 0.25)
    static let fade = Animation.easeOut(duration: 0.2)
    static let gentle = Animation.smooth(duration: 0.45)
    static let drawer = Animation.spring(response: 0.45, dampingFraction: 0.92)

    @MainActor static func reduced(_ animation: Animation) -> Animation {
        UIAccessibility.isReduceMotionEnabled ? .easeInOut(duration: 0.2) : animation
    }

    /// Content arriving in place of a placeholder or another state: a crossfade with a short rise, or a plain fade under Reduce Motion.
    @MainActor static var arrive: AnyTransition {
        UIAccessibility.isReduceMotionEnabled ? .opacity : .opacity.combined(with: .offset(y: 8))
    }
}

@MainActor
enum Haptics {
    static let key = "haptics"
    private static var phone: Bool { UIDevice.current.userInterfaceIdiom == .phone && UserDefaults.standard.object(forKey: key) as? Bool != false }

    static func tap() { guard phone else { return }; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func press() { guard phone else { return }; UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func tick() { guard phone else { return }; UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { guard phone else { return }; UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { guard phone else { return }; UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

/// `sensoryFeedback` on iPhone while haptics are on in Settings; iPads have no haptics.
private struct Haptic<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    let feedback: (Trigger, Trigger) -> SensoryFeedback?
    @AppStorage(Haptics.key) private var enabled = true

    func body(content: Content) -> some View {
        let on = enabled && UIDevice.current.userInterfaceIdiom == .phone
        content.sensoryFeedback(trigger: trigger) { old, new in on ? feedback(old, new) : nil }
    }
}

extension View {
    func haptic<Trigger: Equatable>(_ feedback: SensoryFeedback, trigger: Trigger, when: @escaping (Trigger, Trigger) -> Bool = { _, _ in true }) -> some View {
        modifier(Haptic(trigger: trigger) { when($0, $1) ? feedback : nil })
    }

    func haptic<Trigger: Equatable>(trigger: Trigger, _ feedback: @escaping (Trigger, Trigger) -> SensoryFeedback?) -> some View {
        modifier(Haptic(trigger: trigger, feedback: feedback))
    }

    /// Pull to refresh, with a light tap once it lands.
    func refreshes(_ action: @escaping @Sendable () async -> Void) -> some View { modifier(Refresh(action: action)) }
}

private struct Refresh: ViewModifier {
    let action: @Sendable () async -> Void
    @State private var count = 0

    func body(content: Content) -> some View {
        content
            .refreshable {
                await action()
                count += 1
            }
            .haptic(.impact(weight: .light), trigger: count)
    }
}

enum Temperature {
    /// Whole degrees bare, others to a tenth, below zero with a true minus sign.
    static func format(_ value: Double) -> String {
        (value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)).replacingOccurrences(of: "-", with: "\u{2212}")
    }
}

enum TileIcons {
    private static let symbols: [String: String] = [
        "lightbulb": "lightbulb", "lamp": "lamp.table", "lamp-desk": "lamp.desk", "lamp-floor": "lamp.floor", "lamp-ceiling": "lamp.ceiling",
        "sun": "sun.max", "moon": "moon", "sparkles": "sparkles", "star": "star", "fan": "fan", "air-vent": "air.conditioner.horizontal",
        "wind": "wind", "plug": "poweroutlet.type.b", "power": "power", "zap": "bolt", "tv": "tv", "monitor": "display", "speaker": "hifispeaker",
        "music": "music.note", "gamepad": "gamecontroller", "coffee": "cup.and.saucer", "cooking-pot": "frying.pan", "refrigerator": "refrigerator",
        "microwave": "microwave", "washing-machine": "washer", "bed": "bed.double", "sofa": "sofa", "armchair": "chair.lounge", "bath": "bathtub",
        "shower": "shower", "door": "door.left.hand.open", "lock": "lock", "blinds": "blinds.horizontal.closed", "heater": "heater.vertical",
        "flame": "flame", "snowflake": "snowflake", "droplets": "drop", "leaf": "leaf", "flower": "camera.macro", "router": "wifi.router",
        "car": "car", "baby": "figure.and.child.holdinghands", "dog": "dog", "cat": "cat", "bell": "bell", "house": "house", "lock-open": "lock.open",
        "door-closed": "door.left.hand.closed", "garage": "door.garage.closed", "activity": "figure.walk.motion", "thermometer": "thermometer.medium",
        "battery": "battery.75percent", "gauge": "gauge.with.dots.needle.50percent", "clapperboard": "movieclapper", "play": "play", "shield": "shield",
        "bell-ring": "bell.and.waves.left.and.right", "camera": "video", "calendar": "calendar", "list-checks": "checklist", "clock": "clock",
        "trash": "trash", "recycle": "arrow.3.trianglepath", "pill": "pills", "hourglass": "hourglass", "sticky-note": "note.text", "wifi": "wifi",
        "timer": "timer", "sprout": "leaf", "package": "shippingbox", "user": "person", "users": "person.2", "circle-dot": "circle.circle",
        "shopping-cart": "cart", "megaphone": "megaphone", "siren": "light.beacon.max", "bus": "bus", "train": "tram",
    ]

    static func symbol(_ icon: String) -> String { symbols[icon] ?? "square.grid.2x2" }

    /// Every icon a tile can be given, in the order the pickers offer them.
    static let names = symbols.keys.sorted()

    private static let nameHints: [(String, String)] = [
        ("chandelier|pendant|ceiling", "lamp-ceiling"), ("desk lamp", "lamp-desk"), ("floor lamp|standing lamp", "lamp-floor"), ("lamp", "lamp"),
        ("\\b(tv|television)\\b", "tv"), ("monitor|computer|\\bpc\\b", "monitor"), ("speaker|sonos|stereo", "speaker"), ("coffee|espresso", "coffee"),
        ("kettle|cooker|stove|oven", "cooking-pot"), ("fridge|refrigerator|freezer", "refrigerator"), ("microwave", "microwave"),
        ("washer|dryer|laundry", "washing-machine"), ("heater|radiator", "heater"), ("air ?con|\\bac\\b|purifier|dehumidifier|humidifier", "air-vent"),
        ("router|modem|wi-?fi", "router"), ("game|console|playstation|xbox", "gamepad"), ("christmas|tree|garden|plant", "leaf"), ("night|bedside", "moon"),
    ]

    private static func byName(_ name: String) -> String? {
        nameHints.first { name.range(of: $0.0, options: [.regularExpression, .caseInsensitive]) != nil }?.1
    }

    /// Ports `defaultStyle`: the icon and colour a tile has until someone picks their own.
    static func defaultStyle(_ device: Device) -> (icon: String, color: String) {
        switch device {
        case .light: (byName(device.name) ?? "lightbulb", "amber")
        case .fan: ("fan", "teal")
        case .switch: (byName(device.name) ?? "plug", "green")
        case .lock: ("lock", "blue")
        case .cover(let e): (e.coverClass == "garage" ? "garage" : ["door", "gate"].contains(e.coverClass) ? "door-closed" : "blinds", "graphite")
        case .binarySensor(let e):
            (["motion", "occupancy"].contains(e.sensorClass) ? "activity" : e.sensorClass == "leak" ? "droplets" : e.sensorClass == "smoke" ? "flame" : "door-closed", "orange")
        case .sensor(let e):
            ([ "temperature": "thermometer", "humidity": "droplets", "battery": "battery", "illuminance": "sun"][e.sensorClass] ?? "gauge", "teal")
        case .event(let e): (e.eventClass == "doorbell" ? "bell-ring" : "bell", "rose")
        case .scene(let e): (e.variant == "button" ? "power" : e.variant == "script" ? "play" : "clapperboard", "violet")
        case .thermostat: ("thermometer", "orange")
        case .person: ("user", "blue")
        case .vacuum: ("circle-dot", "teal")
        case .alarm: ("siren", "rose")
        case .todo: ("shopping-cart", "green")
        case .mediaPlayer: ("music", "graphite")
        case .other(let kind, _):
            (["camera": "camera", "media_player": "music", "person": "user", "vacuum": "circle-dot", "alarm": "siren", "todo": "shopping-cart"][kind] ?? "house", "graphite")
        }
    }

    /// The symbol for a device's current state, so an unlocked lock and an open garage read at a glance.
    static func stateSymbol(_ device: Device, icon: String) -> String {
        switch device {
        case .lock(let e) where icon == "lock": e.state == "locked" || e.state == "locking" ? "lock" : "lock.open"
        case .cover(let e) where icon == "garage": e.state == "closed" ? "door.garage.closed" : "door.garage.open"
        case .binarySensor(let e) where icon == "door-closed": e.active ? "door.left.hand.open" : "door.left.hand.closed"
        default: symbol(icon)
        }
    }
}
