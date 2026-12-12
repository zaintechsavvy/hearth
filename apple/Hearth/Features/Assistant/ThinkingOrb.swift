import SwiftUI

/// A soft gradient orb that slowly morphs and breathes while Ask Hearth works; still under Reduce Motion.
struct ThinkingOrb: View {
    var size: CGFloat = 34
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let colors: [Color] = [.indigo, .purple, .pink, .cyan, .mint, .purple, .blue, .indigo, .pink]

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let wave = { (speed: Double, reach: Double) in Float(sin(t * speed) * reach) }
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5 + wave(0.7, 0.2), 0], [1, 0],
                [0, 0.5 + wave(0.9, 0.2)], [0.5 + wave(0.6, 0.25), 0.5 + wave(0.8, 0.25)], [1, 0.5 + wave(1.1, 0.2)],
                [0, 1], [0.5 + wave(0.5, 0.2), 1], [1, 1],
            ], colors: Self.colors)
            .hueRotation(.degrees(sin(t * 0.3) * 25))
            .clipShape(.circle)
            .blur(radius: size * 0.04)
            .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
            .scaleEffect(1 + 0.05 * sin(t * 1.6))
        }
        .frame(width: size, height: size)
        .shadow(color: .purple.opacity(0.3), radius: size * 0.3)
        .accessibilityLabel("Thinking")
    }
}
