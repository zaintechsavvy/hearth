import SwiftUI

/// A colour shuffle for a generated Marble avatar, kept on this device under `avatar.<id>` as `marble:seed`. A style no longer
/// offered, such as Beam, keeps its seed and draws as Marble.
struct AvatarChoice: Equatable {
    var seed: Int

    static func key(_ id: String) -> String { "avatar.\(id)" }

    init(seed: Int) { self.seed = seed }

    init(stored: String) {
        seed = stored.split(separator: ":").last.flatMap { Int($0) } ?? 0
    }

    var stored: String { "marble:\(seed)" }
}

/// A person's avatar, as they chose it on this device when `id` is theirs, otherwise as their name picks it.
struct Avatar: View {
    let name: String
    @AppStorage private var stored: String

    init(name: String, id: String? = nil) {
        self.name = name
        _stored = AppStorage(wrappedValue: "", AvatarChoice.key(id ?? ""))
    }

    var body: some View {
        AvatarArt(name: name, choice: AvatarChoice(stored: stored))
    }

    /// FNV-1a, so the same name draws the same avatar on every launch and device.
    nonisolated static func hash(_ text: String) -> UInt64 {
        text.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }
}

/// One avatar drawn at the size it is given.
struct AvatarArt: View {
    let name: String
    let choice: AvatarChoice

    private static let palette = ["#f2c6a0", "#e59f86", "#9fc8b8", "#86a9cf", "#b9a7d8", "#efd9a4", "#7f9c8f"].map(Color.init(hex:))

    var body: some View {
        var random = SplitMix(seed: Avatar.hash(name) &+ UInt64(choice.seed) &* 0x9E37_79B9_7F4A_7C15)
        let colors = Self.palette.shuffled(using: &random)
        let turns = (0..<4).map { _ in Double.random(in: 0..<1, using: &random) }
        GeometryReader { proxy in
            let side = proxy.size.width
            ZStack { art(colors, turns, side) }
                .frame(width: side, height: side)
                .clipShape(.circle)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func art(_ colors: [Color], _ turns: [Double], _ side: CGFloat) -> some View {
        colors[0]
        ForEach(1..<4, id: \.self) { index in
            Ellipse()
                .fill(colors[index])
                .frame(width: side * 0.9, height: side * 0.45)
                .rotationEffect(.degrees(turns[index] * 360))
                .offset(x: side * (turns[index] - 0.5) * 0.7, y: side * (turns[(index + 1) % 4] - 0.5) * 0.7)
                .blur(radius: side * 0.12)
        }
    }
}

/// A small seeded generator, so a name and a shuffle always draw the same colours.
private struct SplitMix: RandomNumberGenerator {
    var seed: UInt64

    mutating func next() -> UInt64 {
        seed &+= 0x9E37_79B9_7F4A_7C15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
