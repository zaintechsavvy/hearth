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
    private static let lakeBlur: CGFloat = 15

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
                let dark = scheme == .dark
                BlurredImage(image: Self.lake, radius: max(Self.lakeBlur, blur), saturation: dark ? 0.72 : 0.85, brightness: dark ? -0.12 : -0.04)
                    .overlay(Color(red: 0.04, green: 0.08, blue: 0.14).opacity(dark ? 0.38 : 0.14))
                    .overlay(LakeShade(dark: dark))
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

/// The Lake photo's cinematic grade: a navy wash deepening toward the bottom, and a soft vignette at the edges.
private struct LakeShade: View {
    let dark: Bool

    var body: some View {
        LinearGradient(stops: dark ? [
            .init(color: Color(red: 0.06, green: 0.11, blue: 0.18).opacity(0.35), location: 0),
            .init(color: Color(red: 0.07, green: 0.12, blue: 0.19).opacity(0.2), location: 0.35),
            .init(color: Color(red: 0.04, green: 0.07, blue: 0.1).opacity(0.6), location: 0.72),
            .init(color: Color(red: 0.02, green: 0.03, blue: 0.05).opacity(0.9), location: 1),
        ] : [
            .init(color: Color(red: 0.06, green: 0.11, blue: 0.18).opacity(0.25), location: 0),
            .init(color: Color(red: 0.07, green: 0.12, blue: 0.19).opacity(0.08), location: 0.35),
            .init(color: Color(red: 0.07, green: 0.12, blue: 0.19).opacity(0.12), location: 0.72),
            .init(color: Color(red: 0.07, green: 0.12, blue: 0.19).opacity(0.2), location: 1),
        ], startPoint: .top, endPoint: .bottom)
        .overlay {
            GeometryReader { proxy in
                EllipticalGradient(colors: [.clear, Color.black.opacity(dark ? 0.35 : 0.12)], center: .center, startRadiusFraction: 0.45, endRadiusFraction: 0.85)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }
}

/// A photo filling its space, blurred once into a bitmap the size of that space rather than by a live filter, which the
/// glass over it would make the GPU redo every frame the page scrolls.
private struct BlurredImage: View {
    let image: UIImage?
    let radius: Double
    var saturation = 1.0
    var brightness = 0.0
    @State private var size = CGSize.zero
    @State private var blurred: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if radius > 0, let blurred {
                    Image(uiImage: blurred).resizable().scaledToFill()
                } else if let image {
                    Image(uiImage: image).resizable().scaledToFill().blur(radius: radius, opaque: true)
                }
            }
            .clipped()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .task(id: [size.width, size.height, radius, saturation, brightness, Double(image.map { ObjectIdentifier($0).hashValue } ?? 0)]) {
                guard radius > 0, let image, size.width > 0, size.height > 0 else { return }
                blurred = Self.blur(image, radius: radius, saturation: saturation, brightness: brightness, filling: size)
            }
    }

    private static let context = CIContext()
    private static var cache: [String: UIImage] = [:]

    /// Drawn at one pixel a point, which is plenty once blurred, so the radius in pixels is the radius in points.
    private static func blur(_ image: UIImage, radius: Double, saturation: Double, brightness: Double, filling size: CGSize) -> UIImage? {
        let key = "\(ObjectIdentifier(image).hashValue) \(radius) \(saturation) \(brightness) \(Int(size.width))x\(Int(size.height))"
        if let cached = cache[key] { return cached }
        let scale = max(size.width / image.size.width, size.height / image.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded()), format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: CGSize(width: image.size.width * scale, height: image.size.height * scale))) }
        guard let input = CIImage(image: drawn) else { return nil }
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: radius)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: saturation, kCIInputBrightnessKey: brightness])
            .cropped(to: input.extent)
        guard let cgImage = context.createCGImage(output, from: input.extent) else { return nil }
        let result = UIImage(cgImage: cgImage)
        if cache.count > 8 { cache.removeAll() }
        cache[key] = result
        return result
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
        if !subtitle.isEmpty { Text(subtitle).font(.subheadline).foregroundStyle(.primary.opacity(0.75)).contentTransition(.numericText()).lineLimit(1) }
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
