import SwiftUI

/// The person's background from the web app: the built-in Lake photo, a still preset, a mesh preset (dark only), their own gradient, or a photo.
struct Wallpaper: View {
    let background: SyncedBackground
    let photo: UIImage?
    /// The least blur a photo is drawn with, as Settings asks for its wash; presets and gradients are already soft. Lake has no
    /// blur of its own to change and is never softer than `lakeBlur`.
    var blur: CGFloat = 0
    @Environment(\.colorScheme) private var scheme

    private static let meshes: [String: [String]] = [
        "graphite": ["#060709", "#2b2f37", "#525863", "#14161a"],
        "nightfall": ["#06080e", "#1b2740", "#3d5682", "#0f1420"],
        "orchid": ["#09070f", "#272038", "#54457a", "#15111f"],
        "blush": ["#0c0809", "#33202a", "#6e4459", "#171013"],
    ]

    private static let lake = UIImage(named: "Lake")
    private static let lakeBlur: CGFloat = 110

    private var still: (top: Color, bottom: Color) {
        let dark = scheme == .dark
        switch background.wallpaper {
        case "linen": return dark ? (Color(hex: "#1d1a16"), Color(hex: "#0f0d0b")) : (Color(hex: "#f7f3ec"), Color(hex: "#ebe3d6"))
        case "slate": return dark ? (Color(hex: "#151a22"), Color(hex: "#0b0e13")) : (Color(hex: "#f1f4f8"), Color(hex: "#e1e7ef"))
        default: return dark ? (Color(hex: "#1c1d1f"), Color(hex: "#0f1011")) : (Color(hex: "#fdfdfe"), Color(hex: "#f5f6f7"))
        }
    }

    var body: some View {
        ZStack {
            if background.wallpaper == "lake" {
                BlurredImage(image: Self.lake, radius: max(Self.lakeBlur, blur))
                    .overlay(Color.black.opacity(scheme == .dark ? 0.18 : 0))
            } else if background.wallpaper == "photo", let photo {
                BlurredImage(image: photo, radius: max(background.photo?.blur ?? 0, blur))
                    .overlay((scheme == .dark ? Color.black : Color.white).opacity(background.photo?.dim ?? 0))
            } else if let colors = meshColors {
                MeshGradient(width: 3, height: 3, points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.62, 0.42], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1],
                ], colors: colors)
            } else {
                LinearGradient(colors: [still.top, still.bottom], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color.white.opacity(scheme == .dark ? 0.06 : 0.9), .clear], center: .top, startRadius: 0, endRadius: 700)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var meshColors: [Color]? {
        if background.wallpaper == "gradient", let gradient = background.gradient {
            let hexes = scheme == .dark && gradient.dimAtNight ? gradient.night ?? gradient.colors : gradient.colors
            let colors = hexes.map(Color.init(hex:))
            guard let top = colors.first, let bottom = colors.last else { return nil }
            let middle = colors.count > 2 ? colors[1] : top.mix(with: bottom, by: 0.5)
            return [top, top, top.mix(with: middle, by: 0.4), middle, middle.mix(with: bottom, by: 0.3), middle, bottom, bottom.mix(with: middle, by: 0.2), bottom]
        }
        guard scheme == .dark, let mesh = Self.meshes[background.wallpaper]?.map(Color.init(hex:)) else { return nil }
        return [mesh[0], mesh[1], mesh[0], mesh[3], mesh[2], mesh[1], mesh[3], mesh[2], mesh[3]]
    }

    /// Whether text over the top of this background should be light, as the web app's header turns.
    static func isDark(_ background: SyncedBackground, scheme: ColorScheme) -> Bool {
        if scheme == .dark || ["photo", "lake"].contains(background.wallpaper) { return true }
        guard background.wallpaper == "gradient", let top = background.gradient?.colors.first else { return false }
        let value = UInt64(top.dropFirst(), radix: 16) ?? 0
        let luminance = 0.2126 * Double((value >> 16) & 0xff) + 0.7152 * Double((value >> 8) & 0xff) + 0.0722 * Double(value & 0xff)
        return luminance < 140
    }
}

enum Backdrop {
    /// How far Settings blurs the wallpaper behind its rows, which a photo can also be given as its own blur.
    static let settingsBlur: CGFloat = 57
}

/// A photo filling its space, drawn from a bitmap made once off the main thread for that size: blurred at one pixel a point
/// rather than by a live filter, which the glass over it would make the GPU redo every frame the page scrolls, or else
/// downsampled to the screen. Every screen of that size draws the same bitmap from its first frame; until it exists, or
/// while a new size is made, the last one stands in.
private struct BlurredImage: View {
    let image: UIImage?
    let radius: Double
    @Environment(\.displayScale) private var scale
    @State private var last: UIImage?

    var body: some View {
        GeometryReader { proxy in
            let key = image.map { WallpaperBitmap.Key(image: $0, radius: radius, size: proxy.size, scale: scale) }
            ZStack {
                if let shown = key.flatMap(WallpaperBitmap.cached) ?? last {
                    Image(uiImage: shown).resizable().scaledToFill()
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .task(id: key) {
                guard let key, key.size.width > 0, key.size.height > 0 else { return }
                last = await WallpaperBitmap.make(key)
            }
        }
    }
}

@MainActor
private enum WallpaperBitmap {
    struct Key: Hashable, Sendable {
        let image: UIImage
        let radius: Double
        let size: CGSize
        let scale: CGFloat

        static func == (a: Key, b: Key) -> Bool { a.image === b.image && a.radius == b.radius && a.size == b.size && a.scale == b.scale }

        func hash(into hasher: inout Hasher) {
            hasher.combine(ObjectIdentifier(image))
            hasher.combine(radius)
            hasher.combine(size.width)
            hasher.combine(size.height)
        }
    }

    private static var made: [Key: UIImage] = [:]
    private static var making: [Key: Task<UIImage?, Never>] = [:]
    nonisolated private static let context = CIContext()

    static func cached(_ key: Key) -> UIImage? { made[key] }

    static func make(_ key: Key) async -> UIImage? {
        if let hit = made[key] { return hit }
        let task = making[key] ?? Task.detached(priority: .userInitiated) { render(key) }
        making[key] = task
        let result = await task.value
        making[key] = nil
        if let result {
            if made.count > 3 { made.removeAll() }
            made[key] = result
        }
        return result
    }

    /// Blurred at one pixel a point, which is plenty once blurred, so the radius in pixels is the radius in points.
    nonisolated private static func render(_ key: Key) -> UIImage? {
        let image = key.image
        let fill = max(key.size.width / image.size.width, key.size.height / image.size.height)
        let drawn = CGSize(width: (image.size.width * fill).rounded(), height: (image.size.height * fill).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = key.radius > 0 ? 1 : key.scale
        let source = UIGraphicsImageRenderer(size: key.radius > 0 ? drawn : key.size, format: format).image { _ in
            let origin = key.radius > 0 ? .zero : CGPoint(x: (key.size.width - drawn.width) / 2, y: (key.size.height - drawn.height) / 2)
            image.draw(in: CGRect(origin: origin, size: drawn))
        }
        guard key.radius > 0 else { return source }
        guard let input = CIImage(image: source) else { return nil }
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: key.radius).cropped(to: input.extent)
        return context.createCGImage(output, from: input.extent).map { UIImage(cgImage: $0) }
    }
}

/// A page's title and lede on the background, light over a dark one, as the web header turns.
struct PageHeader<Accessory: View>: View {
    let title: String
    let subtitle: String
    /// Sits after the lede on its line, as the dashboard's now playing and live marker do.
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            heading
            HStack(spacing: 10) {
                lede.layoutPriority(1)
                accessory
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .onBackground()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }

    private var heading: some View {
        Text(title).font(.largeTitle.weight(.medium)).contentTransition(.interpolate).lineLimit(1).minimumScaleFactor(0.7)
    }

    @ViewBuilder private var lede: some View {
        if !subtitle.isEmpty { Text(subtitle).font(.subheadline).foregroundStyle(.primary.opacity(0.68)).contentTransition(.numericText()).lineLimit(1) }
    }
}

extension PageHeader where Accessory == EmptyView {
    init(title: String, subtitle: String) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

private struct OnBackground: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.veiled) private var veiled

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, !veiled && Wallpaper.isDark(app.background, scheme: scheme) ? .dark : scheme)
    }
}

extension EnvironmentValues {
    /// Set over a backdrop veiled in the scheme's own ink, where text on it keeps the scheme rather than turning light.
    @Entry var veiled = false
}

extension View {
    /// For text and controls drawn straight on the background rather than on glass.
    func onBackground() -> some View { modifier(OnBackground()) }
}
