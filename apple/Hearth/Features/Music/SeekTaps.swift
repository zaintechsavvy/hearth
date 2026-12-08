import Foundation

enum SeekSide: Hashable, Sendable {
    case back, forward

    static func of(_ x: CGFloat, width: CGFloat) -> SeekSide { x < width / 2 ? .back : .forward }
}

/// Ports `seek-taps.ts`: the taps so far, `streak` ten second steps from `base`, or 0 for a tap still waiting to be told single or double.
struct SeekTaps: Equatable {
    static let step: Double = 10
    static let doubleTap: TimeInterval = 0.25
    static let streakWindow: TimeInterval = 0.7

    var at: Date
    var side: SeekSide
    var streak: Int
    var base: Double

    /// A second tap soon after a first seeks, and each further tap on that side while the seek is fresh adds a step from
    /// where the first seek started, so three quick taps land 30 seconds away however slowly the player confirms.
    static func next(_ last: SeekTaps?, side: SeekSide, position: Double, immediate: Bool, at now: Date = Date()) -> SeekTaps {
        let since = last.map { now.timeIntervalSince($0.at) } ?? .infinity
        if let last, last.streak > 0, since <= streakWindow {
            return last.side == side ? SeekTaps(at: now, side: side, streak: last.streak + 1, base: last.base) : SeekTaps(at: now, side: side, streak: 1, base: position)
        }
        if immediate { return SeekTaps(at: now, side: side, streak: 1, base: position) }
        if let last, last.streak == 0, since <= doubleTap { return SeekTaps(at: now, side: side, streak: 1, base: last.base) }
        return SeekTaps(at: now, side: side, streak: 0, base: position)
    }

    func target(_ duration: Double) -> Double { min(duration, max(0, base + (side == .forward ? 1 : -1) * Double(streak) * Self.step)) }

    var label: String { "\(side == .forward ? "+" : "−")\(Int(Double(streak) * Self.step)) s" }
}
