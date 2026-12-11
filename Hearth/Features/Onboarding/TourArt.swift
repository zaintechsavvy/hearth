import SwiftUI

/// Four tiles from a dashboard, the kitchen light coming on a moment after the page shows.
struct TourTiles: View {
    let shown: Bool
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Grid(horizontalSpacing: Space.s, verticalSpacing: Space.s) {
            GridRow {
                TourTile(symbol: "lamp.ceiling", name: "Kitchen", state: on ? "On · 80%" : "Off", tone: on ? .lit(.tile("amber")) : .rest, tint: .tile("amber"))
                TourTile(symbol: "lock", name: "Front door", state: "Locked", tone: .rest, tint: .tile("blue"))
            }
            GridRow {
                TourTile(symbol: "thermometer.medium", name: "Living room", state: "Heating to 21°", tone: .rest, tint: .tile("orange"))
                TourTile(symbol: "door.garage.closed", name: "Garage", state: "Closed", tone: .rest, tint: .tile("graphite"))
            }
        }
        .task(id: shown) {
            guard shown else { return on = false }
            if reduceMotion { return on = true }
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(Motion.spring) { on = true }
        }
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
        .frame(height: 112)
        .tileSurface(tone)
    }
}

/// Three lines of Activity, one of them several lights turned off together.
struct TourActivity: View {
    private static func entry(_ name: String, _ what: String, room: String? = nil, by: String?, minutes: Double, group: Int = 0) -> ActivityEntry {
        let at = ISO8601.string(Date().addingTimeInterval(-minutes * 60))
        let members = (0..<group).map { ActivityEntry(id: "\(name)\($0)", at: at, name: name, what: what, category: "doors", tone: "info") }
        return ActivityEntry(id: name, at: at, name: name, room: room, what: what, category: "doors", tone: "info", by: by, group: group > 0 ? members : nil)
    }

    private static let entries = [
        entry("Front door", "unlocked", room: "Entry", by: "Sam", minutes: 4),
        entry("Back door", "unlocked and locked", room: "Kitchen", by: "Alex", minutes: 38, group: 2),
        entry("Garage door", "closed", room: "Garage", by: "Alex", minutes: 41),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Today").font(.subheadline.weight(.semibold)).padding(.bottom, Space.xs)
            ForEach(Self.entries) { entry in
                ActivityRow(entry: entry, device: nil, expanded: entry.group == nil ? nil : false).padding(.vertical, Space.s)
                if entry.id != Self.entries.last?.id { Divider().padding(.leading, 32) }
            }
        }
        .padding(Space.m)
        .panel()
    }
}

/// A tablet on the wall, resting as a clock and waking to its tiles in turn.
struct TourWall: View {
    let shown: Bool
    @State private var awake = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(Color(hex: "#111214"))
            .overlay {
                ZStack {
                    if awake {
                        HStack(spacing: 8) {
                            ForEach([("lamp.ceiling", true), ("lock", false), ("thermometer.medium", false)], id: \.0) { symbol, lit in
                                Image(systemName: symbol)
                                    .font(.title3)
                                    .foregroundStyle(lit ? Color.litInk : .white.opacity(0.85))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(lit ? AnyShapeStyle(TileTone.litGradient(.tile("amber"))) : AnyShapeStyle(.white.opacity(0.1))))
                            }
                        }
                        .padding(18)
                        .transition(.opacity)
                    } else {
                        VStack(spacing: 2) {
                            Text("9:41").font(.system(size: 64, weight: .thin, design: .rounded)).monospacedDigit()
                            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.footnote).foregroundStyle(.white.opacity(0.55))
                        }
                        .foregroundStyle(.white.opacity(0.9))
                        .transition(.opacity)
                    }
                }
                .padding(10)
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
        .panel(Radius.large)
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
