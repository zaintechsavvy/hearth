import SwiftUI

/// A leak sensor: calm and dry most of the time, and impossible to miss the moment it gets wet.
struct LeakTile: View {
    let tile: Tile
    let sensor: Entity<BinarySensor>
    @Environment(\.openTile) private var open

    static let alert = Color(hex: "#d8443c")
    private var wet: Bool { sensor.available && sensor.active }
    private var name: String { tile.label ?? sensor.name }
    private var room: String? { tile.options.flag("hideRoom") ? nil : sensor.room }
    private var state: String { !sensor.available ? "Offline" : wet ? "Leak detected" : "Dry" }

    var body: some View {
        content
            .foregroundStyle(wet ? Color.white : .primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(wet ? AnyShapeStyle(LinearGradient(colors: [Self.alert.mix(with: .white, by: 0.12), Self.alert], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.clear))
            .tileSurface(.rest)
            .opacity(sensor.available ? 1 : 0.55)
            .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name), \(state)")
    }

    @ViewBuilder private var content: some View {
        if tile.size == TileSize(2, 2) {
            VStack(alignment: .leading, spacing: 8) {
                LeakDrop(wet: wet, size: 64)
                Spacer(minLength: 0)
                Text(state).font(.title.weight(.medium)).lineLimit(1).minimumScaleFactor(0.6)
                Text(name).font(.headline.weight(.medium)).lineLimit(1)
                Text([room, !sensor.available ? "Not reporting" : wet ? "Water found. Check it now." : "No water found"].compactMap(\.self).joined(separator: " · "))
                    .font(.footnote).foregroundStyle(wet ? Color.white.opacity(0.85) : .secondary).lineLimit(2)
            }
            .padding(20)
        } else if tile.size == TileSize(1, 1) {
            VStack(spacing: 6) {
                dropIcon(28)
                Text(wet ? "Leak" : name).font(.system(size: 12, weight: .medium)).wordLines(wet ? "Leak" : name, 2).multilineTextAlignment(.center)
            }
            .padding(8)
        } else {
            HStack(spacing: 12) {
                dropIcon(20).frame(width: 40, height: 40).background(Circle().fill(wet ? Color.white.opacity(0.22) : Color.primary.opacity(0.08)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text([state, room].compactMap(\.self).joined(separator: " · ")).font(.caption).foregroundStyle(wet ? Color.white.opacity(0.85) : .secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
        }
    }

    private func dropIcon(_ points: CGFloat) -> some View {
        Image(systemName: wet ? "drop.fill" : "drop")
            .font(.system(size: points))
            .foregroundStyle(wet ? Color.white : Color.secondary)
            .symbolEffect(.pulse, options: .repeat(.continuous), isActive: wet)
    }
}

/// A drop that sits still while dry and ripples while wet.
struct LeakDrop: View {
    let wet: Bool
    var size: CGFloat = 64
    @State private var ripple = false

    var body: some View {
        ZStack {
            if wet {
                ForEach(0..<2) { index in
                    Circle().stroke(Color.white.opacity(0.6), lineWidth: 2)
                        .scaleEffect(ripple ? 1.6 : 0.6)
                        .opacity(ripple ? 0 : 0.9)
                        .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false).delay(Double(index) * 0.9), value: ripple)
                }
            }
            Image(systemName: wet ? "drop.fill" : "drop").font(.system(size: size * 0.6, weight: .light)).foregroundStyle(wet ? Color.white : .secondary)
        }
        .frame(width: size, height: size)
        .onAppear { ripple = true }
    }
}

struct LeakControls: View {
    let sensor: Entity<BinarySensor>

    var body: some View {
        let wet = sensor.available && sensor.active
        VStack(spacing: 16) {
            LeakDrop(wet: wet, size: 110)
                .frame(width: 150, height: 150)
                .background(Circle().fill(wet ? LeakTile.alert : Color.clear))
                .glassEffect(.regular, in: .circle)
                .padding(.top, 12)
            Text(!sensor.available ? "Offline" : wet ? "Leak detected" : "Dry").font(.largeTitle.weight(.medium))
            Text(!sensor.available ? "The sensor is not reporting." : wet ? "Water found. Check it now." : "No water found.").foregroundStyle(.secondary)
            if let changed = sensor.changedAt.flatMap(ISO8601.parse) {
                Text("Since \(RelativeTime.string(changed))").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
