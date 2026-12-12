import SwiftUI

private func demoTile(_ device: String, _ kind: String, _ size: TileSize) -> Tile {
    Tile(id: "tile-\(device)", kind: kind, link: "demo:\(device)", size: size, options: [:], at: [:])
}

/// The phone grid's cells across a width: four columns, with rows a little taller than wide.
private struct PhoneCells {
    let width: CGFloat
    private let metrics = GridMetrics(width: 390)

    var gap: CGFloat { metrics.gap }
    var column: CGFloat { (width - 3 * gap) / 4 }
    var row: CGFloat { column * metrics.rowScale }

    func size(_ span: TileSize) -> CGSize {
        CGSize(width: CGFloat(span.columns) * column + CGFloat(span.columns - 1) * gap, height: CGFloat(span.rows) * row + CGFloat(span.rows - 1) * gap)
    }
}

/// The demo home's own tiles as a phone draws them: the thermostat's card, two lights and the ceiling fan, which spins
/// while it is on.
struct TourTiles: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 360

    private static let thermostat = demoTile("thermostat", "thermostat", TileSize(4, 2))
    private static let lights = [demoTile("kitchen-pendants", "light", TileSize(1, 1)), demoTile("porch", "light", TileSize(1, 1))]
    private static let fan = demoTile("bedroom-fan", "fan", TileSize(2, 1))

    var body: some View {
        let cells = PhoneCells(width: width)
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

private extension View {
    /// The tour's cards on the backdrop: a whiter frost in light and a lifted one in dark, with a hairline edge and a soft shadow.
    func tourCard(_ radius: CGFloat = Radius.card) -> some View { modifier(TourCard(radius: radius)) }
}

private struct TourCard: ViewModifier {
    var radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = Radius.card(radius), dark = scheme == .dark
        content
            .background {
                shape.fill(.regularMaterial)
                    .overlay(shape.fill(Color.white.opacity(dark ? 0.08 : 0.72)))
                    .shadow(color: .black.opacity(dark ? 0.45 : 0.1), radius: 18, y: 8)
            }
            .overlay(shape.strokeBorder(Color.primary.opacity(dark ? 0.16 : 0.07)))
    }
}

private struct TourTile: View {
    let symbol: String
    let name: String
    let state: String
    let tone: TileTone
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TileBadge(symbol: symbol, tone: tone, tint: tint, size: 34)
            Spacer(minLength: Space.s)
            Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(tone.primary).lineLimit(1)
            Text(state).font(.caption).foregroundStyle(tone.secondary).lineLimit(1).contentTransition(.opacity)
        }
        .padding(Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tileSurface(tone)
        .tourCard()
    }
}

/// The dashboard's compact thermostat: the room, its target in large digits with the arrows beside, and what it is doing.
private struct TourThermostat: View {
    let target: Double
    let degrees: CGFloat

    private var heating: Bool { target > 20 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Living room").font(.system(size: 14, weight: .medium)).lineLimit(1)
                Spacer(minLength: 4)
                Text("°C").font(.system(size: 14)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    BigDegrees(value: target, size: degrees)
                    Text(heating ? "Heating · Indoor 20°" : "Holding · Indoor 20°").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 4) {
                    Image(systemName: "chevron.up")
                    Image(systemName: "chevron.down")
                }
                .font(.system(size: degrees * 0.5, weight: .light))
            }
        }
        .padding(Space.s)
        .background { ThermostatGlow(heating: heating, cooling: false) }
        .tileSurface(.rest)
        .tourCard()
    }
}

/// A tablet on the wall, resting as the Digital face and waking to its dashboard in turn. Both are drawn at a tablet's
/// size and scaled into the frame, so the clock is the wall's own at the same proportions.
struct TourWall: View {
    let shown: Bool
    @State private var awake = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let screen = CGSize(width: 640, height: 480)

    var body: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(Color(hex: "#111214"))
            .overlay {
                GeometryReader { proxy in
                    ZStack {
                        if awake {
                            TourWallDashboard().transition(.opacity)
                        } else {
                            DigitalGlance(settings: WallSettings(), night: false, size: Self.screen).transition(.opacity)
                        }
                    }
                    .frame(width: Self.screen.width, height: Self.screen.height)
                    .scaleEffect(min(proxy.size.width / Self.screen.width, proxy.size.height / Self.screen.height))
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
                    try? await Task.sleep(for: .seconds(2.4))
                    withAnimation(.smooth(duration: 0.8)) { awake.toggle() }
                }
            }
    }
}

/// The wall's dashboard on a photo: a large thermostat, an Activity tile and lights and doors of mixed sizes.
private struct TourWallDashboard: View {
    private let gap: CGFloat = 12

    private static func entry(_ name: String, _ what: String, room: String, by: String, minutes: Double) -> ActivityEntry {
        ActivityEntry(id: name, at: ISO8601.string(Date().addingTimeInterval(-minutes * 60)), name: name, room: room, what: what, category: "doors", tone: "info", by: by)
    }

    private static let entries = [
        entry("Front door", "unlocked", room: "Entry", by: "Sam", minutes: 4),
        entry("Back door", "unlocked and locked", room: "Kitchen", by: "Alex", minutes: 38),
    ]

    var body: some View {
        HStack(spacing: gap) {
            VStack(spacing: gap) {
                TourThermostat(target: 21, degrees: 72).frame(maxHeight: .infinity).layoutPriority(2)
                HStack(spacing: gap) {
                    TourTile(symbol: "sofa", name: "Lounge", state: "Off", tone: .rest, tint: .tile("amber"))
                    TourTile(symbol: "moon.stars", name: "Good night", state: "Scene", tone: .rest, tint: .tile("violet"))
                }
                .frame(height: 136)
            }
            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    TourTile(symbol: "lamp.ceiling", name: "Kitchen", state: "On · 80%", tone: .lit(.tile("amber")), tint: .tile("amber"))
                    TourTile(symbol: "lock", name: "Front door", state: "Locked", tone: .rest, tint: .tile("blue"))
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Activity").font(.subheadline.weight(.medium))
                    ForEach(Self.entries) { ActivityRow(entry: $0, device: nil, style: .tile) }
                    Spacer(minLength: 0)
                }
                .padding(18)
                .tileSurface(.rest)
                TourTile(symbol: "door.garage.closed", name: "Garage", state: "Closed", tone: .rest, tint: .tile("graphite"))
            }
        }
        .padding(24)
        .background {
            Image("Lake").resizable().scaledToFill().overlay(Color.black.opacity(0.25))
        }
        .clipped()
    }
}

/// The front door's tile and its Unlock button filling under a held finger, then opening.
struct TourHold: View {
    let shown: Bool
    @State private var progress = 0.0
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Space.l) {
            VStack(spacing: Space.s) {
                TileBadge(symbol: open ? "lock.open" : "lock", tone: open ? .on : .rest, tint: .tile("blue"), size: 64)
                VStack(spacing: 2) {
                    Text("Front door").font(.headline)
                    Text(open ? "Unlocked" : "Locked").font(.subheadline).foregroundStyle(.secondary).contentTransition(.opacity)
                }
            }
            Text(open ? "Unlocked" : "Hold to Unlock")
                .font(.headline.weight(.medium))
                .foregroundStyle(Color(uiColor: .systemBackground))
                .frame(width: 220, height: 50)
                .background {
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(uiColor: .label))
                        GeometryReader { proxy in
                            Rectangle().fill(Color(uiColor: .systemBackground).opacity(0.25)).frame(width: proxy.size.width * progress)
                        }
                    }
                    .clipShape(.capsule)
                }
                .contentTransition(.opacity)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity)
        .tourCard(Radius.large)
        .task(id: shown) {
            progress = 0
            open = false
            guard shown, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                withAnimation(.linear(duration: 1.1)) { progress = 1 }
                try? await Task.sleep(for: .seconds(1.1))
                withAnimation(Motion.spring) { open = true }
                try? await Task.sleep(for: .seconds(2))
                withAnimation(Motion.gentle) { open = false; progress = 0 }
            }
        }
    }
}
