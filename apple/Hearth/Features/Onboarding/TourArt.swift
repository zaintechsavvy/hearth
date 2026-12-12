import SwiftUI

/// Four tiles from a dashboard to try: the lights and fan toggle, and the thermostat opens a small card to set it.
struct TourTiles: View {
    let shown: Bool
    @State private var light = false
    @State private var porch = false
    @State private var fan = false
    @State private var target = 21.0
    @State private var dialing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Grid(horizontalSpacing: Space.s, verticalSpacing: Space.s) {
            GridRow {
                TourTile(symbol: "lamp.ceiling", name: "Kitchen", state: light ? "On · 80%" : "Off", tone: light ? .lit(.tile("amber")) : .rest, tint: .tile("amber"))
                    .tourToggle($light)
                TourTile(symbol: "lightbulb", name: "Porch", state: porch ? "On" : "Off", tone: porch ? .lit(.tile("amber")) : .rest, tint: .tile("amber"))
                    .tourToggle($porch)
            }
            GridRow {
                TourThermostat(target: target, degrees: 34).tourToggle($dialing)
                TourTile(symbol: "fan", name: "Ceiling fan", state: fan ? "On" : "Off", tone: fan ? .on : .rest, tint: .tile("teal"))
                    .tourToggle($fan)
            }
        }
        .frame(height: 112 * 2 + Space.s)
        .overlay {
            if dialing {
                TourThermostatCard(target: $target)
                    .tourToggle($dialing)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .task(id: shown) {
            guard shown else { dialing = false; return light = false }
            if reduceMotion { return light = true }
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(Motion.spring) { light = true }
        }
    }
}

private extension View {
    /// A tap flips `value` with a light tap of haptics, as a tile on the dashboard does.
    func tourToggle(_ value: Binding<Bool>) -> some View {
        contentShape(.rect).onTapGesture {
            Haptics.tap()
            withAnimation(Tiles.spring) { value.wrappedValue.toggle() }
        }
    }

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

/// The thermostat opened from its tile: the target between a minus and a plus.
private struct TourThermostatCard: View {
    @Binding var target: Double

    var body: some View {
        VStack(spacing: Space.s) {
            Text("Living room").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: Space.l) {
                step(-0.5, "minus")
                BigDegrees(value: target, size: 56).frame(minWidth: 96)
                step(0.5, "plus")
            }
            Text(target > 20 ? "Heating · Indoor 20°" : "Holding · Indoor 20°").font(.caption).foregroundStyle(.secondary).contentTransition(.opacity)
        }
        .padding(.vertical, Space.l)
        .padding(.horizontal, Space.m)
        .tourCard(Radius.large)
    }

    private func step(_ by: Double, _ symbol: String) -> some View {
        Button {
            Haptics.tick()
            withAnimation(Motion.snappy) { target = min(28, max(12, target + by)) }
        } label: {
            Image(systemName: symbol).font(.title3.weight(.medium)).frame(width: 44, height: 44)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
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
