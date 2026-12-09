import SwiftUI

/// A tile opened large: the controls that do not fit on it, live as the home changes.
struct TileSheet: View {
    let tileId: String
    let pageId: String?
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The controls' own height, which an iPad's fitted sheet takes instead of a tall empty panel.
    @State private var height: CGFloat = 320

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
                    case .light(let light)?: LightDetail(light: light)
                    case .cover(let cover)?: CoverControls(cover: cover)
                    case .thermostat(let thermostat)?: ThermostatControls(device: thermostat)
                    case .mediaPlayer(let player)?: SpeakerPicker(player: player)
                    case let device? where device.kind == "fan" || device.kind == "switch": PowerControls(device: device)
                    case let device?: StateControls(device: device)
                    case nil: ContentUnavailableView("This tile has nothing to control", systemImage: "square.dashed")
                    } }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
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
        .presentationDetents(detents(device))
        .frame(idealHeight: fittedHeight(device))
        .presentationDragIndicator(.visible)
        .presentationSizing(.form.fitted(horizontal: false, vertical: fittedHeight(device) != nil))
        .presentationBackground(.regularMaterial)
    }

    /// iPad shows a centred card fitted to the controls; a phone sheet rises to where its controls end.
    private func detents(_ device: Device?) -> Set<PresentationDetent> {
        if UIDevice.current.userInterfaceIdiom == .pad || device?.kind == "thermostat" { return [.large] }
        return device?.kind == "light" ? [.fraction(0.8), .large] : [.medium, .large]
    }

    /// A thermostat's dial takes the room it is given, so its sheet keeps the full form height; the rest fit their controls.
    private func fittedHeight(_ device: Device?) -> CGFloat? {
        device?.kind == "thermostat" ? nil : height + 64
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
