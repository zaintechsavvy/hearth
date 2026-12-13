import SwiftUI

/// The web's accent choices, for switches, sliders, and selected controls. Neutral keeps the system's own.
enum Accent: String, CaseIterable, Identifiable {
    case neutral, blue, violet, rose, coral, orange, amber, green

    static let key = "accent"
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var color: Color? {
        switch self {
        case .neutral: nil
        case .blue: Color(hex: "#0562ef")
        case .violet: Color(hex: "#7747ff")
        case .rose: Color(hex: "#ed4e9d")
        case .coral: Color(hex: "#f15f55")
        case .orange: Color(hex: "#f48120")
        case .amber: Color(hex: "#f3ad20")
        case .green: Color(hex: "#0db879")
        }
    }
}

/// How much of the background shows through tiles that are off: frosted glass, clear glass, or solid.
enum TileStyle: String, CaseIterable, Identifiable {
    case frosted, clear, solid

    static let key = "tileStyle"
    /// A chosen opacity from 0.05 to 1, or 0 for the style's own.
    static let opacityKey = "tileOpacity"
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var opacity: Double { self == .solid ? 1 : self == .clear ? 0.3 : 0.55 }

    /// The chosen opacity, or the style's own while none is.
    func shown(_ chosen: Double) -> Double { chosen > 0 ? chosen : opacity }

    /// How much a resting tile blurs what is behind it at an opacity: fully from half up, fading to none at 0.
    static func blur(_ opacity: Double) -> Double { min(1, opacity * 2) }

    /// The system background over a resting tile's glass, opaque at 1. Clear glass and dark mode take it in more slowly,
    /// so the background stays in view until the top of the range.
    func tint(_ opacity: Double, dark: Bool) -> Double { self == .clear || dark ? opacity * opacity : opacity }
}
