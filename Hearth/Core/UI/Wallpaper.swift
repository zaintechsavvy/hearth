import SwiftUI

/// The person's background from the web app: the built-in Lake photo, a still preset, a mesh preset (dark only), their own gradient, or a photo.
struct Wallpaper: View {
    let background: SyncedBackground
    let photo: UIImage?
    @Environment(\.colorScheme) private var scheme

    private static let meshes: [String: [String]] = [
        "graphite": ["#060709", "#2b2f37", "#525863", "#14161a"],
        "nightfall": ["#06080e", "#1b2740", "#3d5682", "#0f1420"],
        "orchid": ["#09070f", "#272038", "#54457a", "#15111f"],
        "blush": ["#0c0809", "#33202a", "#6e4459", "#171013"],
    ]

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
                Color.clear.overlay {
                    Image("Lake").resizable().scaledToFill().blur(radius: 7, opaque: true)
                }
                .clipped()
                .overlay(Color.black.opacity(scheme == .dark ? 0.3 : 0))
            } else if background.wallpaper == "photo", let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: background.photo?.blur ?? 0)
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

/// A page's title and lede on the background, light over a dark one, as the web header turns.
struct PageHeader<Accessory: View>: View {
    let title: String
    let subtitle: String
    /// Room kept clear at the trailing edge of the title, for something drawn over the corner such as the wall tablet's
    /// clock; the accessory then takes a line of its own under the lede.
    var cornerClearance: CGFloat = 0
    /// Sits after the lede on its line, as the dashboard's now playing and live marker do.
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            if cornerClearance > 0 {
                heading.padding(.trailing, cornerClearance)
                lede
                accessory.padding(.top, 6)
            } else {
                heading
                HStack(spacing: 10) {
                    lede.layoutPriority(1)
                    accessory
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .onBackground()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }

    private var heading: some View {
        Text(title).font(.largeTitle.bold()).contentTransition(.interpolate).lineLimit(1).minimumScaleFactor(0.7)
    }

    @ViewBuilder private var lede: some View {
        if !subtitle.isEmpty { Text(subtitle).font(.subheadline).foregroundStyle(.secondary).contentTransition(.numericText()).lineLimit(1) }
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

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, Wallpaper.isDark(app.background, scheme: scheme) ? .dark : scheme)
    }
}

extension View {
    /// For text and controls drawn straight on the background rather than on glass.
    func onBackground() -> some View { modifier(OnBackground()) }
}
