import SwiftUI

/// The thermostat full screen, zoomed out of its tile: a large dial, its modes, comfort, the fan and its timer, and the
/// room's history. Side by side when the screen is wider than tall, otherwise one scrolling column.
struct ThermostatScreen: View {
    let tileId: String
    let pageId: String?
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var setter = ThermostatSetter()
    @State private var lock = ScrollLock()
    @State private var range = "24h"
    @State private var history: DeviceHistory?

    private var tile: Tile? {
        guard let snapshot = store.snapshot else { return nil }
        let layout = snapshot.pages.first { $0.id == pageId }?.layout ?? snapshot.pages.first?.layout ?? []
        return DashboardLayout.resolve(layout, devices: snapshot.devices).first { $0.id == tileId }
    }

    private var device: Entity<Thermostat>? {
        if case .thermostat(let thermostat)? = store.snapshot?.device(tile?.link) { thermostat } else { nil }
    }

    var body: some View {
        GeometryReader { proxy in
            if let device {
                let size = proxy.size
                if size.width > size.height {
                    HStack(spacing: 32) {
                        dial(device, side: min(size.height - 120, size.width * 0.5, 600))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        ScrollView { panels(device).padding(.vertical, 8) }
                            .scrollIndicators(.hidden)
                            .scrollDisabled(lock.locked)
                            .frame(width: min(460, size.width * 0.42))
                    }
                    .padding(.horizontal, 32)
                } else {
                    ScrollView {
                        VStack(spacing: 32) {
                            dial(device, side: min(size.width - 40, size.height * 0.56, 600))
                            panels(device).frame(maxWidth: 640)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 40)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDisabled(lock.locked)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .background { background }
        .environment(\.scrollLock, lock)
        .interactiveDismissDisabled(lock.locked)
        .task(id: range) {
            guard let device else { return }
            if let next = try? await store.history(.thermostat(device), range: range) { history = next }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tile?.label ?? device?.name ?? "Thermostat").font(.title3.weight(.medium)).lineLimit(1)
                if let device { Text([device.room == device.name ? nil : device.room, device.actionText].compactMap(\.self).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .medium)).frame(width: 44, height: 44).contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("thermostat-close")
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var background: some View {
        ZStack {
            Wallpaper(background: app.background, photo: app.photo)
            Rectangle().fill(.regularMaterial)
            if let device { ThermostatGlow(heating: device.heating, cooling: device.cooling, pulse: setter.pulse, pulsing: setter.pulsing, resting: 0.32) }
        }
        .ignoresSafeArea()
    }

    private func dial(_ device: Entity<Thermostat>, side: CGFloat) -> some View {
        let target = setter.target(device) ?? device.min
        return VStack(spacing: 24) {
            ThermostatDial(value: target, current: device.current, min: device.min, max: device.max, step: device.step, tone: device.tone,
                           active: device.heating || device.cooling, disabled: device.off || device.target == nil) { value in
                setter.preview(value)
            } onCommit: { value in
                setter.set(value, device, store, reduce: reduce)
            } label: {
                ThermostatReading(target: target, setting: setter.setting, action: device.actionText, detail: device.indoor, fan: device.fanNote(Date()), off: device.off)
            }
            .frame(width: max(200, side), height: max(200, side))
            .accessibilityIdentifier("thermostat-screen-dial")
            ThermostatModeRow(device: device, includeOff: true, height: 44) { mode in setter.send(.thermostatMode(mode), device, store) }
            if let error = setter.error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
    }

    @ViewBuilder private func panels(_ device: Entity<Thermostat>) -> some View {
        VStack(spacing: 14) {
            if !device.presets.isEmpty {
                card("Comfort") {
                    FlowChips(items: device.presets.map { ($0, settingName($0)) }, selected: Set([device.preset].compactMap(\.self))) { preset in
                        if preset != device.preset { setter.send(.thermostatPreset(preset), device, store) }
                    }
                }
            }
            if device.fanTimer != nil, device.fanModes.contains("on"), FanTimer.rest(device.fanModes) != nil {
                card("Fan") { FanTimerControl(device: device, tint: device.tone ?? .primary) { setter.send($0, device, store) } }
            } else if !device.fanModes.isEmpty {
                card("Fan") {
                    FlowChips(items: device.fanModes.map { ($0, settingName($0)) }, selected: Set([device.fanMode].compactMap(\.self))) { mode in
                        if mode != device.fanMode { setter.send(.thermostatFan(mode), device, store) }
                    }
                }
            }
            card("History") {
                HStack(spacing: 6) {
                    ForEach([("24h", "Day"), ("7d", "Week"), ("30d", "Month")], id: \.0) { option in
                        ChoiceChip(label: option.1, selected: range == option.0) { range = option.0 }
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    stat("Now", device.current)
                    stat("Low", history?.min)
                    stat("Average", history?.average)
                    stat("High", history?.max)
                }
                HistoryChart(history: history, tint: device.accent ?? .tile("teal"), format: { "\(Temperature.format(($0 * 10).rounded() / 10))°" })
                    .frame(height: 170)
                    .animation(.smooth(duration: 0.35), value: history)
            }
        }
    }

    private func card(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .systemBackground).opacity(0.42), in: .rect(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.primary.opacity(0.06)))
    }

    private func stat(_ title: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value.map { "\(Temperature.format(($0 * 10).rounded() / 10))°" } ?? "--").font(.title3).monospacedDigit().contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func settingName(_ value: String) -> String {
        let words = value.replacingOccurrences(of: "_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

/// Ports `FanTimer`: the fan as one slider from off through timed runs to on until it is turned off.
private struct FanTimerControl: View {
    let device: Entity<Thermostat>
    let tint: Color
    let send: (DeviceCommand) -> Void
    @State private var draft: Int?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            let left = device.fanMode == "on" ? FanTimer.minutesLeft(device.fanUntil, now: context.date) : nil
            let shown = FanTimer.index(mode: device.fanMode, left: left)
            let at = draft ?? shown
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft == nil ? left.map(FanTimer.duration) ?? FanTimer.label(at) : FanTimer.label(at))
                        .font(.title3.weight(.medium))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(detail(at, left: left, now: context.date)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
                StopSlider(count: FanTimer.stops.count, index: at, tint: tint, mark: FanTimer.mark) { draft = $0 } onCommit: { index in
                    draft = nil
                    if index != shown { send(.thermostatFanTimer(FanTimer.stops[index])) }
                }
                .accessibilityLabel("Fan")
                .accessibilityValue(FanTimer.label(at))
            }
            .animation(.smooth(duration: 0.25), value: at)
        }
    }

    private func detail(_ index: Int, left: Int?, now: Date) -> String {
        guard let minutes = FanTimer.stops[index] else { return device.fanTimer == "native" ? "The thermostat stops it after 12 hours" : "No timer" }
        if minutes == 0 { return FanTimer.rest(device.fanModes) == "auto" ? "Runs with heating and cooling" : "Off" }
        let end = draft == nil ? device.fanUntil.flatMap(ISO8601.parse) ?? now.addingTimeInterval(Double(minutes) * 60) : now.addingTimeInterval(Double(minutes) * 60)
        return "Off at \(end.formatted(date: .omitted, time: .shortened))"
    }
}

/// A track of evenly spaced stops a finger drags between, with a mark under each.
private struct StopSlider: View {
    let count: Int
    let index: Int
    let tint: Color
    let mark: (Int) -> String
    let onInput: (Int) -> Void
    let onCommit: (Int) -> Void
    @Environment(\.scrollLock) private var lock
    @State private var dragging = false

    var body: some View {
        GeometryReader { proxy in
            let inset: CGFloat = 12
            let width = proxy.size.width - inset * 2
            let x = { (i: Int) in inset + width * CGFloat(i) / CGFloat(count - 1) }
            let stop = { (location: CGFloat) in Swift.min(count - 1, Swift.max(0, Int(((location - inset) / width * CGFloat(count - 1)).rounded()))) }
            ZStack(alignment: .topLeading) {
                Capsule().fill(Color.primary.opacity(0.1)).frame(width: width, height: 6).offset(x: inset, y: 11)
                Capsule().fill(tint).frame(width: Swift.max(6, x(index) - inset), height: 6).offset(x: inset, y: 11)
                Circle().fill(Color(white: 0.99))
                    .overlay(Circle().stroke(tint, lineWidth: 2))
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .frame(width: 24, height: 24)
                    .scaleEffect(dragging ? 1.15 : 1)
                    .offset(x: x(index) - 12, y: 2)
                ForEach(0..<count, id: \.self) { i in
                    Text(mark(i)).font(.caption2).monospacedDigit().foregroundStyle(i == index ? Color.primary : Color.secondary)
                        .fixedSize()
                        .position(x: x(i), y: 42)
                }
            }
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !dragging { dragging = true; lock?.locked = true }
                        let next = stop(drag.location.x)
                        if next != index { Haptics.tick(); onInput(next) }
                    }
                    .onEnded { drag in
                        dragging = false
                        lock?.locked = false
                        onCommit(stop(drag.location.x))
                    }
            )
        }
        .frame(height: 52)
        .animation(.smooth(duration: 0.2), value: dragging)
        .accessibilityElement()
        .accessibilityAdjustableAction { direction in onCommit(Swift.min(count - 1, Swift.max(0, index + (direction == .increment ? 1 : -1)))) }
    }
}
