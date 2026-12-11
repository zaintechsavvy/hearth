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
    /// A chosen opacity from 0.1 to 1, or 0 for the style's own.
    static let opacityKey = "tileOpacity"
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var opacity: Double { self == .solid ? 1 : self == .clear ? 0.3 : 0.55 }

    /// The white under a resting tile's glass in light mode, so a dark wallpaper does not grey it.
    var lightFill: Double { self == .solid ? 0.92 : self == .clear ? 0.2 : 0.5 }

    /// The fill under a resting tile's glass: none for the glass styles, unless an opacity is chosen.
    func fill(_ chosen: Double) -> Double {
        chosen > 0 ? max(0, (chosen - 0.3) / 0.7) * 0.92 : self == .solid ? 0.92 : 0
    }
}
