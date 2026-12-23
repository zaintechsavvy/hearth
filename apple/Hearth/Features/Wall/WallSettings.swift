import Foundation

/// How this screen behaves as a wall tablet, kept on the device under the web's `hearth-wall` key and shape, since each
/// tablet hangs somewhere different. `wakeOnApproach`, `wakeOn` and `dimAtNight` are the app's own.
struct WallSettings: Codable, Hashable, Sendable {
    enum KeepAwake: String, Codable, CaseIterable, Sendable { case always, inUse = "in-use", never }
    enum Face: String, Codable, CaseIterable, Sendable { case digital, analog, luxury, words, daylight }
    enum SecondHand: String, Codable, CaseIterable, Sendable { case tick, smooth, off }
    enum DigitLayout: String, Codable, Sendable { case inline, stacked }
    enum PhotoSource: String, Codable, Sendable { case uploads, immich }
    enum FrameClock: String, Codable, Sendable { case corner, center }
    enum Moments: String, Codable, Sendable { case all, chosen, off }

    var enabled = false
    var idleMinutes: Double = 5
    var dimAtNight = false
    var dimFrom = "22:30"
    var dimTo = "07:00"
    var dimLevel = 0.2
    var wakeSensors: [String] = []
    /// The devices that wake the screen, nil until someone edits the list; see `waking(_:)`.
    var wakeOn: [String]?
    var keepAwake = KeepAwake.always
    var awakeMinutes: Double = 5
    var darkRest = false
    var clockColor = "white"
    var customColor = "#7aa7ff"
    var clockBrightness = 1.0
    var clockFace = Face.digital
    var handColor: String?
    var secondHand = SecondHand.tick
    var digitLayout = DigitLayout.inline
    var digitScale = 1.0
    var nightRed = true
    var redBrightness = 0.3
    var frame = false
    var frameSource = PhotoSource.uploads
    var frameSeconds: Double = 20
    var frameAtNight = false
    var frameClock = FrameClock.corner
    var moments = Moments.all
    var momentDevices: [String] = []
    var momentsResting = true
    var doorbellCall = true
    var wakeOnApproach = false

    static let key = "hearth-wall"

    static func load(_ defaults: UserDefaults = .standard) -> WallSettings {
        let stored = defaults.object(forKey: key)
        let data = (stored as? String).map { Data($0.utf8) } ?? stored.flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        return data.flatMap { try? JSONDecoder().decode(WallSettings.self, from: $0) } ?? WallSettings()
    }

    func save(_ defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }

    var restOn: RestOn {
        get { darkRest ? .dark : frame ? .photos : .clock }
        set { darkRest = newValue == .dark; frame = newValue == .photos }
    }

    enum RestOn: String, CaseIterable, Identifiable {
        case clock, photos, dark
        var id: String { rawValue }
        var title: String { self == .dark ? "Dark screen" : rawValue.capitalized }
    }

    /// Whether `date` falls in the night window, which may run past midnight. There is none while night dimming is off.
    func isNight(_ date: Date) -> Bool {
        guard dimAtNight else { return false }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let from = Self.minutes(dimFrom), to = Self.minutes(dimTo)
        if from == to { return false }
        return from < to ? now >= from && now < to : now >= from || now < to
    }

    /// How bright the resting clock shows: its own brightness by day, the red brightness at night when red, otherwise dimmed
    /// with the dashboard. The red is lifted over the web's because the backlight already dims at night here.
    func restBrightness(night: Bool) -> Double {
        !night ? clockBrightness : nightRed ? min(1, 0.2 + redBrightness * 1.6) : clockBrightness * (1 - dimLevel * 0.6)
    }

    /// Moments and notices dim with the dashboard at night, never too dark to read.
    func overlayBrightness(night: Bool) -> Double { night ? max(0.35, 1 - dimLevel) : 1 }

    func showsPhotos(night: Bool) -> Bool { frame && !(night && !frameAtNight) }

    static func minutes(_ time: String) -> Int {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : 0
    }

    static func time(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60 % 24, minutes % 60) }
}

extension WallSettings {
    /// Each key falls back to its default on its own, so one the web added later or a value the app does not know never loses the rest.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback }
        let d = WallSettings()
        enabled = value(.enabled, d.enabled)
        idleMinutes = value(.idleMinutes, d.idleMinutes)
        dimAtNight = value(.dimAtNight, d.dimAtNight)
        dimFrom = value(.dimFrom, d.dimFrom)
        dimTo = value(.dimTo, d.dimTo)
        dimLevel = value(.dimLevel, d.dimLevel)
        wakeSensors = value(.wakeSensors, d.wakeSensors)
        wakeOn = value(.wakeOn, d.wakeOn)
        keepAwake = value(.keepAwake, value(.keepAwake, true) ? d.keepAwake : .never)
        awakeMinutes = value(.awakeMinutes, d.awakeMinutes)
        darkRest = value(.darkRest, d.darkRest)
        clockColor = value(.clockColor, d.clockColor)
        customColor = value(.customColor, d.customColor)
        clockBrightness = value(.clockBrightness, d.clockBrightness)
        clockFace = value(.clockFace, d.clockFace)
        handColor = value(.handColor, d.handColor)
        secondHand = value(.secondHand, d.secondHand)
        digitLayout = value(.digitLayout, d.digitLayout)
        digitScale = value(.digitScale, d.digitScale)
        nightRed = value(.nightRed, d.nightRed)
        redBrightness = value(.redBrightness, d.redBrightness)
        frame = value(.frame, d.frame)
        frameSource = value(.frameSource, d.frameSource)
        frameSeconds = value(.frameSeconds, d.frameSeconds)
        frameAtNight = value(.frameAtNight, d.frameAtNight)
        frameClock = value(.frameClock, d.frameClock)
        moments = value(.moments, d.moments)
        momentDevices = value(.momentDevices, d.momentDevices)
        momentsResting = value(.momentsResting, d.momentsResting)
        doorbellCall = value(.doorbellCall, d.doorbellCall)
        wakeOnApproach = value(.wakeOnApproach, d.wakeOnApproach)
    }
}
