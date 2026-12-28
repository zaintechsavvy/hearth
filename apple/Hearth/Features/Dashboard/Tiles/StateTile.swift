import SwiftUI

/// Locks, garage doors and blinds, door and motion sensors, readings, doorbells, and scenes from a connection.
struct StateTile: View {
    let tile: Tile
    let device: Device
    let pinOpens: Bool
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var error: String?
    @State private var ran = false
    @State private var hold = HoldState()

    private var style: (icon: String, color: String) { TileIcons.defaultStyle(device) }
    private var icon: String { TileIcons.stateSymbol(device, icon: tile.icon ?? style.icon) }
    private var tint: Color { Color.tile(tile.color ?? style.color) }
    /// Unlocked or open stays on the resting surface, told by `stateColor` alone, rather than lit like a switch.
    private var tone: TileTone {
        guard (device.state.active && !guards) || ran else { return .rest }
        return tile.options.flag("glow") ? .lit(tint) : .on
    }
    private var text: String { error.map { _ in "Try again" } ?? (ran ? "Done" : device.state.text) }
    /// The command, when it opens the home with a hold: the household's method, or always for an Apple Home device.
    private var held: DeviceCommand? {
        guard device.available, let command = device.tapCommand, device.isSensitive(command), !pinOpens || device.isHomeKit else { return nil }
        return command
    }
    private var tall: Bool { tile.size.rows >= 2 && ["lock", "cover"].contains(device.kind) }
    private var hintText: String? { hold.hint ? held.map { "Hold to \($0.actionWord.lowercased())" } : nil }
    /// Under the name: how to hold, an error, or the state, hidden on request except a sensor's reading, which is the point.
    private var state: String? { hintText ?? error ?? (tile.options.flag("hideStatus") && device.kind != "sensor" ? nil : text) }

    var body: some View {
        content
            .animation(HoldToAct.calm, value: text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if !tall { HoldFill(state: hold, shape: Tiles.shape) } }
            .tileSurface(tone)
            .opacity(device.available ? 1 : 0.55)
            .holdable(!tall, enabled: held != nil, verb: held?.actionWord ?? "", name: device.name, state: $hold, perform: act)
            .tileGesture(onTap: tapAction, onHold: { open(tile.id) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(device.name), \(device.state.text)")
            .accessibilityValue(hintText ?? "")
            .accessibilityHint(held.map { tall ? "Touch and hold \($0.actionWord) to \($0.actionWord.lowercased())." : "Touch and hold to \($0.actionWord.lowercased())." } ?? "")
            .accessibilityActions { if let held { Button(held.actionWord) { hold.confirming = true } } }
            .onChange(of: ran) { _, value in
                guard value else { return }
                Task { try? await Task.sleep(for: .seconds(2)); ran = false }
            }
    }

    private var type: TileType { TileType(tile.size, regular: sizeClass == .regular) }
    private var name: String { tile.label ?? device.name }
    private var room: String? { tile.options.flag("hideRoom") || hintText != nil || error != nil ? nil : device.room }

    /// A lock, garage, door or gate, which shuts the home.
    private var guards: Bool {
        if case .cover(let cover) = device { return ["garage", "door", "gate"].contains(cover.coverClass) }
        return device.kind == "lock"
    }

    /// A lock, garage, door or gate reads calm while shut and in the warning tone while open, from across a room.
    private var stateColor: Color? {
        if error != nil { return .red }
        guard hintText == nil, device.available, !device.unknown, guards else { return nil }
        return device.state.active ? tone.warning : tone.calm
    }

    private var iconColor: Color {
        if let stateColor, error == nil { return stateColor }
        return tone == .rest ? TileTone.rest.secondary : tone == .on ? tint : tone.primary
    }

    @ViewBuilder private var content: some View {
        if tall, let command = device.tapCommand {
            let inset: CGFloat = type.shape == .large ? 10 : 8
            VStack(alignment: .leading, spacing: type.shape == .large ? 12 : 8) {
                VStack(alignment: .leading, spacing: 0) {
                    TileBadge(symbol: icon, tone: tone, tint: tint, size: type.badge, color: iconColor)
                        .contentTransition(.symbolEffect(.replace))
                    Spacer(minLength: 4)
                    TileCaption(name: name, room: type.shape == .large ? room : nil, state: text, type: type, ink: tone, stateColor: stateColor)
                }
                .padding([.top, .horizontal], type.padding - inset)
                let button = RoundedRectangle(cornerRadius: Tiles.radius - inset, style: .continuous)
                HoldLabel(word: command.actionWord, state: hold)
                    .tileValue()
                    .font(.system(size: type.stateSize + 1, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: type.shape == .large ? 44 : 36)
                    .foregroundStyle(tone == .rest ? Color.primary : Color.white)
                    .background { HoldFill(state: hold, shape: button) }
                    .background(button.fill(actionFill))
                    .overlay(button.strokeBorder(Color.primary.opacity(tone == .rest ? 0.08 : 0), lineWidth: 1))
                    .contentShape(button)
                    .holdToAct(command.actionWord, device.name, enabled: held != nil, state: $hold, perform: act)
            }
            .padding(inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if tile.size.rows == 1, tile.size.columns > 1 {
            HStack(spacing: 12) {
                TileBadge(symbol: icon, tone: tone, tint: tint, size: type.badge, color: iconColor)
                    .contentTransition(.symbolEffect(.replace))
                TileCaption(name: name, room: room, state: state, type: type, ink: tone, stateColor: stateColor)
            }
            .padding(.horizontal, type.padding)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: type.icon))
                    .foregroundStyle(iconColor)
                    .contentTransition(.symbolEffect(.replace))
                Spacer(minLength: 4)
                TileCaption(name: name, room: type.shape == .small ? nil : room, state: type.shape == .small && error != nil ? text : state, type: type, ink: tone, stateColor: stateColor)
            }
            .padding(type.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var tapAction: (() -> Void)? {
        if held != nil { return { withAnimation(HoldToAct.calm) { hold.tapped() } } }
        guard device.tapCommand != nil else { return nil }
        return { tap() }
    }

    private var actionFill: Color {
        if tone != .rest { return .onInk }
        return scheme == .dark ? Color.white.opacity(0.1) : Color.white.opacity(0.7)
    }

    /// With the PIN, a tap opens the tile's sheet straight to the PIN pad, which the server checks.
    private func tap() {
        guard device.available, let command = device.tapCommand else { return }
        if device.isSensitive(command) { return open(tile.id) }
        Haptics.tap()
        send(command)
    }

    private func act() {
        if let held { send(held) }
    }

    private func send(_ command: DeviceCommand) {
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

private extension View {
    @ViewBuilder func holdable(_ whole: Bool, enabled: Bool, verb: String, name: String, state: Binding<HoldState>, perform: @escaping () -> Void) -> some View {
        if whole { holdToAct(verb, name, enabled: enabled, state: state, perform: perform) } else { self }
    }
}
