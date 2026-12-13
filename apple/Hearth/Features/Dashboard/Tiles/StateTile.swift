import SwiftUI

/// Locks, garage doors and blinds, door and motion sensors, readings, doorbells, and scenes from a connection.
struct StateTile: View {
    let tile: Tile
    let device: Device
    let pinOpens: Bool
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @Environment(\.colorScheme) private var scheme
    @State private var error: String?
    @State private var ran = false
    @State private var hold = HoldState()

    private var style: (icon: String, color: String) { TileIcons.defaultStyle(device) }
    private var icon: String { TileIcons.stateSymbol(device, icon: tile.icon ?? style.icon) }
    private var tint: Color { Color.tile(tile.color ?? style.color) }
    private var tone: TileTone {
        guard device.state.active || ran else { return .rest }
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
    private var meta: String {
        hintText ?? error ?? [tile.options.flag("hideRoom") ? nil : device.room, tile.options.flag("hideStatus") && device.kind != "sensor" ? nil : text].compactMap(\.self).joined(separator: " · ")
    }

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

    @ViewBuilder private var content: some View {
        if tall, let command = device.tapCommand {
            let large = tile.size.columns >= 2
            let inset: CGFloat = large ? 10 : 8
            VStack(alignment: .leading, spacing: large ? 8 : 6) {
                VStack(alignment: .leading, spacing: large ? 8 : 4) {
                    Image(systemName: icon)
                        .font(.system(size: large ? 26 : 22, weight: .regular))
                        .foregroundStyle(tone == .on ? tint : tone.primary)
                        .contentTransition(.symbolEffect(.replace))
                        .padding(.top, 4)
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(text)
                            .font(large ? .title2.weight(.semibold) : .headline)
                            .contentTransition(.interpolate)
                        Text(tile.label ?? device.name).font(large ? .headline : .subheadline.weight(.semibold)).wordLines(tile.label ?? device.name, 2)
                        if let room = device.room, !tile.options.flag("hideRoom") { Text(room).font(.footnote).foregroundStyle(tone.secondary) }
                    }
                }
                .padding([.top, .horizontal], (large ? 20 : 14) - inset)
                let button = RoundedRectangle(cornerRadius: Tiles.radius - inset, style: .continuous)
                let accent = actionTint(command)
                HoldLabel(word: command.actionWord, state: hold)
                    .font(large ? .body.weight(.semibold) : .subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: large ? 36 : 30)
                    .foregroundStyle(accent != nil || tone != .rest ? Color.white : Color.primary)
                    .background { HoldFill(state: hold, shape: button, color: accent == nil ? .primary.opacity(0.14) : .white.opacity(0.3)) }
                    .background(button.fill(accent ?? actionFill))
                    .overlay(button.strokeBorder(Color.primary.opacity(tone == .rest && accent == nil ? 0.08 : 0), lineWidth: 1))
                    .contentShape(button)
                    .holdToAct(command.actionWord, device.name, enabled: held != nil, state: $hold, perform: act)
            }
            .foregroundStyle(tone.primary)
            .padding(inset)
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
                Text(hintText ?? tile.label ?? device.name).font(.system(size: 12, weight: .semibold)).multilineTextAlignment(.center).wordLines(hintText ?? tile.label ?? device.name, 2).contentTransition(.opacity)
                if device.kind != "sensor", hintText == nil { Text(text).font(.system(size: 11)).foregroundStyle(tone.secondary).lineLimit(1) }
            }
            .foregroundStyle(tone.primary)
            .padding(8)
        } else {
            HStack(spacing: 12) {
                TileBadge(symbol: icon, tone: tone, tint: tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tile.label ?? device.name).font(.subheadline.weight(.semibold)).wordLines(tile.label ?? device.name, 2)
                    Text(meta).contentTransition(.opacity).font(.caption).foregroundStyle(error == nil ? tone.secondary : .red).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(tone.primary)
            .padding(.horizontal, 14)
        }
    }

    private var tapAction: (() -> Void)? {
        if held != nil { return { withAnimation(HoldToAct.calm) { hold.tapped() } } }
        guard device.tapCommand != nil else { return nil }
        return { tap() }
    }

    /// Unlocking is blue and opening a garage, door or gate orange, so the two never read as the same button.
    private func actionTint(_ command: DeviceCommand) -> Color? {
        guard device.available, device.isSensitive(command) else { return nil }
        return device.kind == "lock" ? Color.tile("blue") : Color.tile("orange")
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
