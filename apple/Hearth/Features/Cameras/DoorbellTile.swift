import SwiftUI

/// A doorbell: when it last rang, lit for ten seconds after a ring. A tap looks at the door through its camera.
struct DoorbellTile: View {
    let tile: Tile
    let doorbell: Entity<Event>
    @Environment(\.openTile) private var open
    @Environment(\.lookAtDoor) private var look
    @State private var ringing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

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

    private var type: TileType { TileType(tile.size, regular: sizeClass == .regular) }
    private var room: String? { tile.options.flag("hideRoom") ? nil : doorbell.room }

    @ViewBuilder private var content: some View {
        if tile.size.rows == 1, tile.size.columns > 1 {
            HStack(spacing: 12) {
                TileBadge(symbol: symbol, tone: tone, tint: tint, size: type.badge)
                    .symbolVariant(ringing ? .fill : .none)
                    .symbolEffect(.wiggle, options: .repeat(.continuous), isActive: ringing && !reduceMotion)
                TileCaption(name: tile.label ?? doorbell.name, room: room, state: text, type: type, ink: tone)
            }
            .padding(.horizontal, type.padding)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Image(systemName: symbol)
                        .font(.system(size: type.icon))
                        .symbolVariant(ringing ? .fill : .none)
                        .foregroundStyle(ringing ? tint : TileTone.rest.secondary)
                        .symbolEffect(.wiggle, options: .repeat(.continuous), isActive: ringing && !reduceMotion)
                    Spacer(minLength: 0)
                    if doorbell.camera != nil, type.shape != .small { Image(systemName: "video.fill").font(.system(size: type.stateSize)).foregroundStyle(tone.secondary) }
                }
                Spacer(minLength: 4)
                TileCaption(name: tile.label ?? doorbell.name, room: type.shape == .small ? nil : room, state: text, type: type, ink: tone)
            }
            .padding(type.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
