import SwiftUI

/// A generated avatar in the manner of Boring Avatars: shapes and gradients from a small calm palette, drawn from a
/// person's name so they always get the same one until they choose a style or shuffle its colours.
enum AvatarStyle: String, CaseIterable, Identifiable {
    case marble, beam, ring, sunset

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// A chosen style and colour shuffle, kept on this device under `avatar.<id>` as `style:seed`.
struct AvatarChoice: Equatable {
    var style: AvatarStyle
    var seed: Int

    static func key(_ id: String) -> String { "avatar.\(id)" }

    init(style: AvatarStyle, seed: Int) {
        self.style = style
        self.seed = seed
    }

    /// The stored choice, or the one the name picks.
    init(stored: String, name: String) {
        let parts = stored.split(separator: ":")
        let hash = Avatar.hash(name)
        style = parts.first.flatMap { AvatarStyle(rawValue: String($0)) } ?? AvatarStyle.allCases[Int(hash % UInt64(AvatarStyle.allCases.count))]
        seed = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
    }

    var stored: String { "\(style.rawValue):\(seed)" }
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
        AvatarArt(name: name, choice: AvatarChoice(stored: stored, name: name))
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
        switch choice.style {
        case .marble:
            colors[0]
            ForEach(1..<4, id: \.self) { index in
                Ellipse()
                    .fill(colors[index])
                    .frame(width: side * 0.9, height: side * 0.45)
                    .rotationEffect(.degrees(turns[index] * 360))
                    .offset(x: side * (turns[index] - 0.5) * 0.7, y: side * (turns[(index + 1) % 4] - 0.5) * 0.7)
                    .blur(radius: side * 0.12)
            }
        case .beam:
            let tilt = (turns[0] - 0.5) * 50
            colors[0]
            RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
                .fill(colors[1])
                .frame(width: side * 0.78, height: side * 0.78)
                .rotationEffect(.degrees(tilt))
                .offset(x: side * (turns[1] - 0.5) * 0.2, y: side * 0.06)
            VStack(spacing: side * 0.1) {
                HStack(spacing: side * 0.2) {
                    Capsule().frame(width: side * 0.07, height: side * 0.1)
                    Capsule().frame(width: side * 0.07, height: side * 0.1)
                }
                Capsule().frame(width: side * (0.14 + turns[2] * 0.12), height: side * 0.05)
            }
            .foregroundStyle(Color(hex: "#2d2a32").opacity(0.75))
            .rotationEffect(.degrees(tilt * 0.6))
            .offset(x: side * (turns[1] - 0.5) * 0.2, y: side * 0.08)
        case .ring:
            ForEach(0..<4, id: \.self) { index in
                Circle().fill(colors[index]).frame(width: side * (1 - CGFloat(index) * 0.24), height: side * (1 - CGFloat(index) * 0.24))
            }
            Rectangle().fill(colors[4].opacity(0.55)).frame(width: side, height: side / 2).offset(y: side / 4).rotationEffect(.degrees(turns[0] * 360)).blendMode(.softLight)
        case .sunset:
            VStack(spacing: 0) {
                LinearGradient(colors: [colors[0], colors[1]], startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [colors[2], colors[3]], startPoint: .top, endPoint: .bottom)
            }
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
