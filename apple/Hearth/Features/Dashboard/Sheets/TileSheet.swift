import SwiftUI

/// A tile opened large: the controls that do not fit on it, live as the home changes.
struct TileSheet: View {
    let tileId: String
    let pageId: String?
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var tile: Tile? {
        guard let snapshot = store.snapshot else { return nil }
        let layout = snapshot.pages.first { $0.id == pageId }?.layout ?? snapshot.pages.first?.layout ?? []
        return DashboardLayout.resolve(layout, devices: snapshot.devices).first { $0.id == tileId }
    }

    var body: some View {
        let device = store.snapshot?.device(tile?.link)
        NavigationStack {
            ScrollView {
                Group {
                    if let tile, EverydayTile.kinds.contains(tile.kind) { EverydaySheet(tile: tile) }
                    else if let tile, HouseholdTile.kinds.contains(tile.kind) { HouseholdSheet(tile: tile) }
                    else if let tile, GadgetTile.handles(tile, device) { GadgetSheet(tile: tile, device: device) }
                    else { switch device {
                    case _ where tile?.kind == "camera": if let tile { CameraPanel(tile: tile) }
                    case .light(let light)?: LightControls(light: light)
                    case .thermostat(let thermostat)?: ThermostatControls(device: thermostat)
                    case .mediaPlayer(let player)?: SpeakerPicker(player: player)
                    case let device? where device.kind == "fan" || device.kind == "switch": PowerControls(device: device)
                    case let device?: StateControls(device: device)
                    case nil: ContentUnavailableView("This tile has nothing to control", systemImage: "square.dashed")
                    } }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle(tile?.label ?? device?.name ?? tile.map { KindInfo.label($0.kind) } ?? "")
            .navigationSubtitle(device.map { [$0.room, $0.state.text].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ") } ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .presentationDetents(device?.kind == "thermostat" ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// A tall level a finger drags directly, relative to where it lands, like the web's level pill.
struct VerticalSlider: View {
    var value: Double
    var tint: Color
    var label: String
    var lit = true
    var onCommit: (Double) -> Void
    @State private var from: Double?
    @State private var draft: Double?

    var body: some View {
        let shown = draft ?? value
        GeometryReader { proxy in
            let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
            ZStack(alignment: .bottom) {
                Rectangle().fill(lit ? AnyShapeStyle(TileTone.litGradient(tint)) : AnyShapeStyle(tint.gradient))
                    .frame(height: proxy.size.height * shown / 100)
                Text(shown == 0 ? "Off" : "\(Int(shown))%")
                    .font(.title2.weight(.medium))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: shown))
                    .foregroundStyle(shown > 85 ? Color.litInk : Color.primary)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 22)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .clipShape(shape)
            .glassEffect(.regular.interactive(), in: shape)
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let start = from ?? value
                        from = start
                        let next = min(100, max(0, (start - drag.translation.height / proxy.size.height * 100).rounded()))
                        if Int(next / 10) != Int(shown / 10) { Haptics.tick() }
                        draft = next
                    }
                    .onEnded { _ in
                        if let draft { onCommit(draft) }
                        from = nil
                        draft = nil
                    }
            )
            .animation(from == nil ? Tiles.spring : nil, value: shown)
        }
        .frame(width: 132, height: 300)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(shown == 0 ? "Off" : "\(Int(shown))%")
        .accessibilityAdjustableAction { direction in onCommit(min(100, max(0, value + (direction == .increment ? 10 : -10)))) }
    }
}

struct LightControls: View {
    let light: Entity<Light>
    @Environment(HomeStore.self) private var store
    @State private var error: String?

    private static let hues: [Double] = [0, 28, 48, 130, 195, 230, 265, 315]
    private var device: Device { .light(light) }
    private var tint: Color { light.colorMode == "color" ? Color.light(light.color) ?? .tile("amber") : .tile("amber") }

    var body: some View {
        VStack(spacing: 24) {
            if light.dimmable {
                VerticalSlider(value: light.on ? light.brightness : 0, tint: tint, label: "\(light.name) brightness") { value in
                    send(value == 0 ? .power(false) : .brightness(value))
                }
            }
            PowerButton(on: light.on) { send(.power(!light.on)) }
            if let range = light.temperatureRange {
                swatches("Whites", [2700, 4000, 6000].filter { $0 >= range.min && $0 <= range.max }.map { kelvin in
                    (Color(hue: 0.11, saturation: max(0, (6500 - kelvin) / 9000), brightness: 1), light.colorMode == "white" && abs((light.temperature ?? 0) - kelvin) < 300, DeviceCommand.temperature(kelvin: kelvin))
                })
            }
            if light.supportsColor {
                swatches("Colours", Self.hues.map { hue in
                    (Color(hue: hue / 360, saturation: 0.7, brightness: 1), light.colorMode == "color" && abs((light.color?.hue ?? -99) - hue) < 8, DeviceCommand.color(hue: hue, saturation: 80))
                })
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func swatches(_ title: String, _ items: [(Color, Bool, DeviceCommand)]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                ForEach(items.indices, id: \.self) { index in
                    let (color, selected, command) = items[index]
                    Button {
                        Haptics.tick()
                        send(command)
                    } label: {
                        Circle().fill(color)
                            .frame(width: 36, height: 36)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(selected ? 0.8 : 0.1), lineWidth: selected ? 2.5 : 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func send(_ command: DeviceCommand) {
        Task {
            do { try await store.send(device, command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

struct PowerButton: View {
    var on: Bool
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Label(on ? "Turn off" : "Turn on", systemImage: "power")
                .font(.headline.weight(.medium))
                .frame(maxWidth: 260)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
    }
}

/// Switches and fans: a speed for a fan that has one, otherwise a big switch.
struct PowerControls: View {
    let device: Device
    @Environment(HomeStore.self) private var store
    @State private var error: String?

    var body: some View {
        VStack(spacing: 24) {
            if case .fan(let fan) = device, fan.adjustable {
                VerticalSlider(value: fan.on ? fan.speed : 0, tint: .tile("teal"), label: "\(fan.name) speed", lit: false) { value in
                    send(.fanSpeed(value))
                }
            } else {
                Image(systemName: TileIcons.symbol(TileIcons.defaultStyle(device).icon))
                    .font(.system(size: 64, weight: .light))
                    .symbolVariant(device.isOn ? .fill : .none)
                    .foregroundStyle(device.isOn ? Color.tile(TileIcons.defaultStyle(device).color) : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 160, height: 160)
                    .glassEffect(device.isOn ? .regular.tint(Color.tile(TileIcons.defaultStyle(device).color).opacity(0.25)) : .regular, in: .circle)
                    .padding(.top, 12)
            }
            PowerButton(on: device.isOn) { send(.power(!device.isOn)) }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func send(_ command: DeviceCommand) {
        Task {
            do { try await store.send(device, command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

/// Locks, garage doors, sensors, and readings: their state large, and the one thing a tap does.
struct StateControls: View {
    let device: Device
    @Environment(HomeStore.self) private var store
    @State private var error: String?

    var body: some View {
        let style = TileIcons.defaultStyle(device)
        let active = device.state.active
        VStack(spacing: 20) {
            Image(systemName: TileIcons.stateSymbol(device, icon: style.icon))
                .font(.system(size: 60, weight: .light))
                .symbolVariant(active ? .fill : .none)
                .foregroundStyle(active ? Color.tile(style.color) : .secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 150, height: 150)
                .glassEffect(.regular, in: .circle)
                .padding(.top, 12)
            Text(device.state.text).font(.largeTitle.weight(.medium)).contentTransition(.interpolate)
            if let changed = device.base.changedAt.flatMap(ISO8601.parse) {
                Text("Since \(RelativeTime.string(changed))").font(.subheadline).foregroundStyle(.secondary)
            }
            if let command = device.tapCommand, device.available {
                if device.isSensitive(command) {
                    if store.snapshot?.openMethod == "pin" {
                        PinEntry(verb: command.actionWord) { pin in try await store.send(device, command, pin: pin) }
                    } else {
                        HoldButton(label: "Hold to \(command.actionWord.lowercased())") { send(command) }
                    }
                } else {
                    Button {
                        Haptics.tap()
                        send(command)
                    } label: {
                        Text(command.actionWord).font(.headline.weight(.medium)).frame(maxWidth: 260).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.onInk)
                    .controlSize(.large)
                }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .frame(maxWidth: .infinity)
    }

    private func send(_ command: DeviceCommand) {
        Task {
            do { try await store.send(device, command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}
