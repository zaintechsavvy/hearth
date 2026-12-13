import SwiftUI

private func demoTile(_ device: String, _ kind: String, _ size: TileSize) -> Tile {
    Tile(id: "tile-\(device)", kind: kind, link: "demo:\(device)", size: size, options: [:], at: [:])
}

/// Four of the dashboard's columns across a width: the phone's, with rows a little taller than wide, or the tablet's square
/// cells and wider gaps.
private struct PhoneCells {
    let width: CGFloat
    var tablet = false
    private var metrics: GridMetrics { GridMetrics(width: tablet ? 800 : 390) }

    var gap: CGFloat { metrics.gap }
    var column: CGFloat { (width - 3 * gap) / 4 }
    var row: CGFloat { column * metrics.rowScale }

    func size(_ span: TileSize) -> CGSize {
        CGSize(width: CGFloat(span.columns) * column + CGFloat(span.columns - 1) * gap, height: CGFloat(span.rows) * row + CGFloat(span.rows - 1) * gap)
    }
}

/// The demo home's own tiles as the phone or tablet draws them: the thermostat's card, two lights and the ceiling fan, which spins
/// while it is on.
struct TourTiles: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = 360

    private static let thermostat = demoTile("thermostat", "thermostat", TileSize(4, 2))
    private static let lights = [demoTile("kitchen-pendants", "light", TileSize(1, 1)), demoTile("porch", "light", TileSize(1, 1))]
    private static let fan = demoTile("bedroom-fan", "fan", TileSize(2, 1))

    var body: some View {
        let cells = PhoneCells(width: width, tablet: sizeClass == .regular)
        Group {
            if let snapshot = store.snapshot {
                GlassEffectContainer(spacing: 0) {
                    VStack(spacing: cells.gap) {
                        cell(Self.thermostat, snapshot, cells)
                        HStack(spacing: cells.gap) {
                            ForEach(Self.lights) { cell($0, snapshot, cells) }
                            cell(Self.fan, snapshot, cells)
                                .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion && snapshot.device(Self.fan.link)?.isOn == true)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: cells.size(TileSize(4, 3)).height)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private func cell(_ tile: Tile, _ snapshot: HomeSnapshot, _ cells: PhoneCells) -> some View {
        let size = cells.size(tile.size)
        return TileView(tile: tile, snapshot: snapshot).frame(width: size.width, height: size.height)
    }
}

/// A tablet on the wall, resting as the Digital face and waking to the template picker's first template in turn. Each is
/// drawn at a tablet's size and scaled into the frame.
struct TourWall: View {
    let shown: Bool
    @State private var awake = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let clock = CGSize(width: 640, height: 480)
    private static let screen = CGSize(width: 1180, height: 885)

    var body: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(Color(hex: "#111214"))
            .overlay {
                GeometryReader { proxy in
                    ZStack {
                        if awake {
                            TourWallHome(size: Self.screen).fitted(Self.screen, in: proxy.size).transition(.opacity)
                        } else {
                            DigitalGlance(settings: WallSettings(), night: false, size: Self.clock).fitted(Self.clock, in: proxy.size).transition(.opacity)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .clipShape(.rect(cornerRadius: 18, style: .continuous))
                .padding(8)
            }
            .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color(hex: "#2c2d31"), lineWidth: 8) }
            .aspectRatio(4 / 3, contentMode: .fit)
            .shadow(color: .black.opacity(0.18), radius: 18, y: 10)
            .environment(\.colorScheme, .dark)
            .task(id: shown) {
                awake = false
                guard shown, !reduceMotion else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(awake ? 3.4 : 2.4))
                    withAnimation(.smooth(duration: 0.8)) { awake.toggle() }
                }
            }
    }
}

private extension View {
    func fitted(_ size: CGSize, in bounds: CGSize) -> some View {
        frame(width: size.width, height: size.height).scaleEffect(min(bounds.width / size.width, bounds.height / size.height))
    }
}

/// The first template filled with the demo home's devices on the dashboard's grid, over the Lake.
private struct TourWallHome: View {
    let size: CGSize
    @Environment(HomeStore.self) private var store
    @State private var tiles: [Tile] = []

    var body: some View {
        let width = size.width - WallCorner.inset * 2
        Group {
            if let snapshot = store.snapshot {
                DashboardGrid(tiles: tiles, snapshot: snapshot, metrics: GridMetrics(width: width), pages: .constant(1)).frame(width: width)
            }
        }
        .padding(WallCorner.inset)
        .frame(width: size.width, height: size.height, alignment: .top)
        .background { Wallpaper(background: .lake, photo: nil) }
        .clipped()
        .allowsHitTesting(false)
        .task {
            guard tiles.isEmpty, let devices = store.snapshot?.devices, let template = try? await store.templates().first else { return }
            tiles = DashboardLayout.resolve(template.tiles, devices: devices)
        }
    }
}

/// The demo home's front door as its large tile, opened with the dashboard's own press and hold. On iPad it is drawn at
/// half again the phone's size, so the Unlock button sits low under room to read the door's state.
struct TourHold: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

    private static let lock = demoTile("front-lock", "lock", TileSize(2, 2))

    var body: some View {
        let size = PhoneCells(width: sizeClass == .regular ? 600 : 390).size(Self.lock.size)
        if let snapshot = store.snapshot {
            TileView(tile: Self.lock, snapshot: snapshot).frame(width: size.width, height: size.height)
        }
    }
}
