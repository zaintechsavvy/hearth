import SwiftUI

/// Locks, garage doors and blinds, door and motion sensors, readings, doorbells, and scenes from a connection.
struct StateTile: View {
    let tile: Tile
    let device: Device
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @Environment(\.confirmCommand) private var confirm
    @Environment(\.colorScheme) private var scheme
    @State private var error: String?
    @State private var ran = false

    private var style: (icon: String, color: String) { TileIcons.defaultStyle(device) }
    private var icon: String { TileIcons.stateSymbol(device, icon: tile.icon ?? style.icon) }
    private var tint: Color { Color.tile(tile.color ?? style.color) }
    private var tone: TileTone {
        guard device.state.active || ran else { return .rest }
        return tile.options.flag("glow") ? .lit(tint) : .on
    }
    private var text: String { error.map { _ in "Try again" } ?? (ran ? "Done" : device.state.text) }
    private var meta: String {
        error ?? [tile.options.flag("hideRoom") ? nil : device.room, tile.options.flag("hideStatus") && device.kind != "sensor" ? nil : text].compactMap(\.self).joined(separator: " · ")
    }

    var body: some View {
        content
            .animation(Motion.snappy, value: text)
            .tileSurface(tone)
            .opacity(device.available ? 1 : 0.55)
            .tileGesture(onTap: device.tapCommand == nil ? { open(tile.id) } : tap, onHold: { open(tile.id) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(device.name), \(device.state.text)")
            .onChange(of: ran) { _, value in
                guard value else { return }
                Task { try? await Task.sleep(for: .seconds(2)); ran = false }
            }
    }

    @ViewBuilder private var content: some View {
        let tall = tile.size.rows >= 2 && ["lock", "cover"].contains(device.kind)
        if tall, let command = device.tapCommand {
            let large = tile.size.columns >= 2
            VStack(alignment: .leading, spacing: large ? 10 : 6) {
                TileBadge(symbol: icon, tone: tone, tint: tint, size: large ? 56 : 46)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text)
                        .font(large ? .title.weight(.semibold) : .title3.weight(.semibold))
                        .contentTransition(.interpolate)
                    Text(tile.label ?? device.name).font(large ? .headline : .subheadline.weight(.semibold)).wordLines(tile.label ?? device.name, 2)
                    if let room = device.room, !tile.options.flag("hideRoom") { Text(room).font(.footnote).foregroundStyle(tone.secondary) }
                }
                Text(command.actionWord)
                    .font(large ? .body.weight(.medium) : .subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .frame(height: large ? 46 : 38)
                    .foregroundStyle(tone == .rest ? Color.primary : Color.white)
                    .background(RoundedRectangle(cornerRadius: Tiles.radius - 14, style: .continuous).fill(actionFill))
                    .overlay(RoundedRectangle(cornerRadius: Tiles.radius - 14, style: .continuous).strokeBorder(Color.primary.opacity(tone == .rest ? 0.08 : 0), lineWidth: 1))
            }
            .foregroundStyle(tone.primary)
            .padding(large ? 20 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if tile.size == TileSize(1, 1) {
            VStack(spacing: 6) {
                if device.kind == "sensor" {
                    Text(text).font(.title3.weight(.medium)).monospacedDigit()
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 28, weight: .regular))
                        .foregroundStyle(tone == .rest ? Color.secondary : tint)
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(tile.label ?? device.name).font(.system(size: 12, weight: .semibold)).multilineTextAlignment(.center).wordLines(tile.label ?? device.name, 2)
                if device.kind != "sensor" { Text(text).font(.system(size: 11)).foregroundStyle(tone.secondary).lineLimit(1) }
            }
            .foregroundStyle(tone.primary)
            .padding(8)
        } else {
            HStack(spacing: 12) {
                TileBadge(symbol: icon, tone: tone, tint: tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tile.label ?? device.name).font(.subheadline.weight(.semibold)).wordLines(tile.label ?? device.name, 2)
                    Text(meta).font(.caption).foregroundStyle(error == nil ? tone.secondary : .red).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(tone.primary)
            .padding(.horizontal, 14)
        }
    }

    private var actionFill: Color {
        if tone != .rest { return .onInk }
        return scheme == .dark ? Color.white.opacity(0.1) : Color.white.opacity(0.7)
    }

    private func tap() {
        guard device.available, let command = device.tapCommand else { return }
        if device.isSensitive(command) { return confirm((device, command)) }
        Haptics.tap()
        Task {
            do {
                try await store.send(device, command)
                error = nil
                if device.kind == "scene" { ran = true; Haptics.success() }
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }
}
