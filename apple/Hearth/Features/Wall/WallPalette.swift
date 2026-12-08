import SwiftUI

/// A colour given in OKLCH, as the web's stylesheets write them: lightness 0 to 1, chroma, and hue in degrees.
struct OKLCH: Hashable, Sendable {
    var l: Double
    var c: Double
    var h: Double
    var alpha: Double = 1

    init(_ l: Double, _ c: Double, _ h: Double, _ alpha: Double = 1) {
        self.l = l
        self.c = c
        self.h = h
        self.alpha = alpha
    }

    var color: Color {
        let a = c * cos(h * .pi / 180), b = c * sin(h * .pi / 180)
        let l3 = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m3 = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s3 = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
        let clamp = { (value: Double) in min(1, max(0, value)) }
        return Color(.sRGBLinear,
                     red: clamp(4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3),
                     green: clamp(-1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3),
                     blue: clamp(-0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3),
                     opacity: alpha)
    }
}

/// The wall tablet's clock colours from `src/lib/wall.ts`: the digits, the analog face's fill, and the luxury dial.
enum WallPalette {
    static let names = ["white", "warm", "amber", "red", "green", "blue", "violet"]

    static let clock: [String: OKLCH] = [
        "white": OKLCH(0.96, 0, 0), "warm": OKLCH(0.90, 0.05, 75), "amber": OKLCH(0.80, 0.14, 72), "red": OKLCH(0.64, 0.17, 25),
        "green": OKLCH(0.80, 0.13, 150), "blue": OKLCH(0.78, 0.1, 240), "violet": OKLCH(0.76, 0.12, 300),
    ]
    static let face: [String: OKLCH] = [
        "white": OKLCH(0.93, 0.004, 250), "warm": OKLCH(0.90, 0.045, 75), "amber": OKLCH(0.85, 0.12, 78), "red": OKLCH(0.80, 0.09, 25),
        "green": OKLCH(0.86, 0.09, 155), "blue": OKLCH(0.84, 0.09, 225), "violet": OKLCH(0.83, 0.08, 300),
    ]
    static let dial: [String: OKLCH] = [
        "white": OKLCH(0.88, 0.006, 250), "warm": OKLCH(0.80, 0.05, 80), "amber": OKLCH(0.62, 0.11, 75), "red": OKLCH(0.34, 0.11, 20),
        "green": OKLCH(0.36, 0.08, 160), "blue": OKLCH(0.36, 0.1, 255), "violet": OKLCH(0.32, 0.09, 300),
    ]

    static let nightRed = OKLCH(0.58, 0.15, 25).color
    static let nightRedDim = OKLCH(0.46, 0.13, 25).color

    static let handChoices: [(label: String, hex: String?)] = [
        ("The face's own", nil), ("White", "#f7f7f5"), ("Black", "#1d1f24"), ("Gold", "#e2c27a"), ("Rose gold", "#e8a98f"), ("Red", "#e2503f"),
    ]

    /// A palette's colour for the settings, or the person's own; `light` says whether text on it should be dark.
    static func pick(_ palette: [String: OKLCH], _ settings: WallSettings) -> (color: Color, light: Bool) {
        if settings.clockColor == "custom" { return (Color(hex: settings.customColor), hexIsLight(settings.customColor)) }
        let value = palette[settings.clockColor] ?? palette["white"]!
        return (value.color, value.l > 0.62)
    }

    static func hexIsLight(_ hex: String) -> Bool {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        let channel = { (shift: UInt64) -> Double in
            let c = Double((value >> shift) & 0xff) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0) > 0.3
    }

    static func hex(_ color: Color) -> String {
        let resolved = color.resolve(in: EnvironmentValues())
        let byte = { (value: Float) in Int((min(1, max(0, value)) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", byte(resolved.red), byte(resolved.green), byte(resolved.blue))
    }
}
