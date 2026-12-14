import SwiftUI
import UIKit

struct LoadedArt: Sendable {
    let image: UIImage
    /// The cover's most colourful tone, softened to sit behind text; nil for a grey cover.
    let tint: Color?
}

/// Covers, loaded once each. The server's own paths carry the bearer token; the demo's are bundled.
@MainActor
final class ArtworkCache {
    static let shared = ArtworkCache()
    private var loaded: [String: LoadedArt] = [:]
    private var pending: [String: Task<LoadedArt?, Never>] = [:]

    func cached(_ address: String?) -> LoadedArt? { address.flatMap { loaded[$0] } }

    func load(_ address: String, client: APIClient?) async -> LoadedArt? {
        if let hit = loaded[address] { return hit }
        let task = pending[address] ?? Task.detached { await Self.fetch(address, client) }
        pending[address] = task
        let art = await task.value
        pending[address] = nil
        if let art { loaded[address] = art }
        return art
    }

    nonisolated private static func fetch(_ address: String, _ client: APIClient?) async -> LoadedArt? {
        let image: UIImage?
        if let name = demoAsset(address) {
            image = UIImage(named: name).flatMap { rendered($0, side: 900) }
        } else if let client, let data = try? await client.image(address) {
            image = UIImage(data: data)?.preparingForDisplay()
        } else {
            image = nil
        }
        return image.map { LoadedArt(image: $0, tint: tint($0)) }
    }

    nonisolated private static func demoAsset(_ address: String) -> String? {
        guard address.hasPrefix("/demo/covers/") else { return nil }
        return "DemoCover" + (address.split(separator: "/").last?.split(separator: ".").first ?? "")
    }

    nonisolated private static func rendered(_ image: UIImage, side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in image.draw(in: CGRect(x: 0, y: 0, width: side, height: side)) }
    }

    /// Ports `loadTint`: the most vivid of a few sampled tones, scored by saturation away from black and white.
    nonisolated private static func tint(_ image: UIImage) -> Color? {
        guard let cg = image.cgImage else { return nil }
        let side = 8
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
        var best: (score: Double, hue: Double, saturation: Double) = (-1, 0, 0)
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[index]) / 255, g = Double(pixels[index + 1]) / 255, b = Double(pixels[index + 2]) / 255
            let high = max(r, g, b), low = min(r, g, b), lightness = (high + low) / 2, spread = high - low
            guard spread > 0 else { continue }
            let saturation = spread / (1 - abs(2 * lightness - 1))
            let hue = high == r ? ((g - b) / spread).truncatingRemainder(dividingBy: 6) : high == g ? (b - r) / spread + 2 : (r - g) / spread + 4
            let score = saturation * (1 - abs(lightness - 0.5))
            if score > best.score { best = (score, (hue * 60 + 360).truncatingRemainder(dividingBy: 360), saturation) }
        }
        guard best.saturation > 0.14 else { return nil }
        let s = min(best.saturation, 0.62), l = 0.58, value = l + s * min(l, 1 - l)
        return Color(hue: best.hue / 360, saturation: value == 0 ? 0 : 2 * (1 - l / value), brightness: value)
    }
}

/// A cover, or a note on a soft square until it loads or when there is none.
struct ArtworkView: View {
    let address: String?
    var radius: CGFloat = 8
    var symbol = "music.note"
    var liked = false
    @Environment(HomeStore.self) private var store
    @State private var art: LoadedArt?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Rectangle()
            .fill(liked ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#4b3fb8"), Color(hex: "#9f8cf0")], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.primary.opacity(0.07)))
            .overlay {
                if let art = ArtworkCache.shared.cached(address) ?? art {
                    Image(uiImage: art.image).resizable().scaledToFill().transition(.opacity)
                } else {
                    GeometryReader { proxy in
                        Image(systemName: symbol)
                            .font(.system(size: max(16, proxy.size.width * 0.28), weight: .medium))
                            .foregroundStyle(liked ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .clipShape(shape)
            .task(id: address) {
                guard let address else { art = nil; return }
                let client: APIClient? = if case .server(let client) = store.backend { client } else { nil }
                let loaded = await ArtworkCache.shared.load(address, client: client)
                withAnimation(.easeOut(duration: 0.2)) { art = loaded }
            }
    }
}

/// The cover of what plays, loaded for its tint and backdrop.
struct ArtworkTint: ViewModifier {
    let address: String?
    @Binding var art: LoadedArt?
    @Environment(HomeStore.self) private var store

    func body(content: Content) -> some View {
        content.task(id: address) {
            guard let address else { art = nil; return }
            let client: APIClient? = if case .server(let client) = store.backend { client } else { nil }
            let loaded = await ArtworkCache.shared.load(address, client: client)
            withAnimation(.smooth(duration: 0.6)) { art = loaded }
        }
    }
}

extension View {
    func artwork(_ address: String?, into art: Binding<LoadedArt?>) -> some View { modifier(ArtworkTint(address: address, art: art)) }
}
