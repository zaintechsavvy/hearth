import SwiftUI

/// A doorbell: when it last rang, lit for ten seconds after a ring. A tap looks at the door through its camera.
struct DoorbellTile: View {
    let tile: Tile
    let doorbell: Entity<Event>
    @Environment(\.openTile) private var open
    @Environment(\.lookAtDoor) private var look
    @State private var ringing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let litFor: TimeInterval = 10

    private var tint: Color { Color.tile(tile.color ?? "rose") }
    private var tone: TileTone { ringing ? (tile.options.flag("glow") ? .lit(tint) : .on) : .rest }
    private var device: Device { .event(doorbell) }
    private var text: String { ringing ? "Ringing now" : device.state.text }
    private var symbol: String { TileIcons.symbol(tile.icon ?? "bell-ring") }

    var body: some View {
        content
            .tileSurface(tone)
            .opacity(doorbell.available ? 1 : 0.55)
            .tileGesture(onTap: doorbell.available ? { Haptics.tap(); look(doorbell) } : nil, onHold: { open(tile.id) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(tile.label ?? doorbell.name), \(text)")
            .accessibilityHint("Shows who is at the door")
            .task(id: doorbell.last) { await light() }
    }

    @ViewBuilder private var content: some View {
        if tile.size == TileSize(1, 1) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 28))
                    .symbolVariant(ringing ? .fill : .none)
                    .foregroundStyle(ringing ? tint : Color.secondary)
                    .symbolEffect(.wiggle, options: .repeat(.continuous), isActive: ringing && !reduceMotion)
                Text(tile.label ?? doorbell.name).font(.system(size: 12, weight: .medium)).wordLines(tile.label ?? doorbell.name, 2)
                Text(text).font(.system(size: 11)).foregroundStyle(tone.secondary).lineLimit(1)
            }
            .foregroundStyle(tone.primary)
            .padding(8)
        } else {
            HStack(spacing: 12) {
                TileBadge(symbol: symbol, tone: tone, tint: tint)
                    .symbolEffect(.wiggle, options: .repeat(.continuous), isActive: ringing && !reduceMotion)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tile.label ?? doorbell.name).font(.subheadline.weight(.medium)).wordLines(tile.label ?? doorbell.name, 2)
                    Text([tile.options.flag("hideRoom") ? nil : doorbell.room, text].compactMap(\.self).joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(tone.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if doorbell.camera != nil { Image(systemName: "video.fill").font(.caption).foregroundStyle(tone.secondary) }
            }
            .foregroundStyle(tone.primary)
            .padding(.horizontal, 14)
        }
    }

    private func light() async {
        guard let rang = doorbell.last.flatMap(ISO8601.parse) else { return ringing = false }
        let left = rang.addingTimeInterval(Self.litFor).timeIntervalSinceNow
        guard left > 0 else { return ringing = false }
        withAnimation(Tiles.spring) { ringing = true }
        try? await Task.sleep(for: .seconds(left))
        withAnimation(Tiles.spring) { ringing = false }
    }
}
