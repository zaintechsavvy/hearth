import SwiftUI

/// Where each thermostat tile sits on screen, kept by the tiles themselves, so the full screen can grow out of one and
/// land back on it. Written outside any body, so a scroll never redraws the dashboard.
@MainActor
final class TileFrames {
    var frames: [String: CGRect] = [:]
}

extension EnvironmentValues {
    @Entry var tileFrames: TileFrames?
}

/// The thermostat full screen: a large dial, its modes, comfort, the fan and its timer, and the room's history, side by
/// side when the screen is wider than tall, otherwise one scrolling column.
///
/// It is presented without the system's animation over a clear background, then grows out of its tile itself as a card
/// whose controls fade in as it grows. A swipe down from the top or a pinch shrinks it back, following the finger, and
/// it springs onto the tile, which never left the grid, carrying the finger's speed.
struct ThermostatScreen: View {
    let tileId: String
    let pageId: String?
    let close: () -> Void
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(\.tileFrames) private var tileFrames
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var setter = ThermostatSetter()
    @State private var lock = ScrollLock()
    @State private var range = "24h"
    @State private var history: DeviceHistory?
    @State private var rect = CGRect.zero
    @State private var bounds = CGRect.zero
    @State private var shown = false
    @State private var visible = false
    @State private var opened = false
    @State private var atTop = true
    @State private var dismissing = false
    @State private var closing = false

    private static let spring = Animation.spring(duration: 0.5, bounce: 0)
    private static let calm = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.28)

    private var tile: Tile? {
        guard let snapshot = store.snapshot else { return nil }
        let layout = snapshot.pages.first { $0.id == pageId }?.layout ?? snapshot.pages.first?.layout ?? []
        return DashboardLayout.resolve(layout, devices: snapshot.devices).first { $0.id == tileId }
    }

    private var device: Entity<Thermostat>? {
        if case .thermostat(let thermostat)? = store.snapshot?.device(tile?.link) { thermostat } else { nil }
    }

    var body: some View {
        GeometryReader { outer in
            let insets = outer.safeAreaInsets
            GeometryReader { proxy in
                let full = CGRect(origin: .zero, size: proxy.size)
                let source = source(in: full)
                MorphCard(rect: shown ? rect : source, full: full, tile: source.size) {
                    background
                } screen: {
                    screen(full.size, insets: insets)
                }
                .opacity(visible ? 1 : 0)
                .gesture(pinch(full), including: closing ? .none : .all)
                .onChange(of: full, initial: true) { _, full in
                    bounds = full
                    guard shown, !dismissing, !closing else { return }
                    if opened { rect = full } else { withAnimation(Self.spring) { rect = full } }
                }
                .task {
                    if bounds.isEmpty { bounds = full }
                    open()
                }
            }
            .ignoresSafeArea()
        }
        .environment(\.scrollLock, lock)
        .task(id: range) {
            guard let device, let next = try? await store.history(.thermostat(device), range: range) else { return }
            withAnimation(reduce ? nil : .easeInOut(duration: 0.3)) { history = next }
        }
    }

    private func source(in full: CGRect) -> CGRect {
        if let frame = tileFrames?.frames[tileId], frame.width > 0 { return frame }
        return full.insetBy(dx: full.width * 0.3, dy: full.height * 0.3)
    }

    /// Runs from a task, outside the transaction that presented the cover without animation, which would swallow the growth.
    private func open() {
        shown = true
        guard !reduce else {
            rect = bounds
            opened = true
            return withAnimation(.easeInOut(duration: 0.3)) { visible = true }
        }
        rect = source(in: bounds)
        visible = true
        withAnimation(Self.spring) { rect = bounds } completion: { opened = true }
    }

    /// Springs back onto the tile from wherever a finger has left it, at the speed the card was moving, then takes the
    /// cover away without its animation once the spring has settled.
    private func shrink(velocity: CGFloat = 0) {
        guard !closing else { return }
        closing = true
        lock.locked = false
        guard !reduce else { return withAnimation(.easeInOut(duration: 0.25)) { visible = false } completion: { close() } }
        let target = source(in: bounds)
        withAnimation(spring(velocity, toward: target), completionCriteria: .removed) { rect = target } completion: { close() }
    }

    private func settle(velocity: CGFloat) {
        lock.locked = false
        withAnimation(spring(velocity, toward: bounds)) { rect = bounds }
    }

    /// A spring seeded with the card's vertical speed, which SwiftUI takes as a share of the distance left per second.
    private func spring(_ velocity: CGFloat, toward target: CGRect) -> Animation {
        let travel = target.midY - rect.midY
        let share = abs(travel) > 1 ? velocity / travel : 0
        return .interpolatingSpring(duration: 0.5, bounce: 0, initialVelocity: max(-8, min(8, share)))
    }

    /// Following the finger: the card takes on the tile's shape as it is pulled down, three quarters of the way at most,
    /// and moves with it, giving way less the further it goes.
    private func follow(_ translation: CGSize, _ full: CGRect) {
        let down = max(0, translation.height)
        let tile = source(in: full).size
        let share = 0.75 * min(1, down / (full.height * 0.7))
        let size = CGSize(width: full.width + (tile.width - full.width) * share, height: full.height + (tile.height - full.height) * share)
        let x = (translation.width < 0 ? -1 : 1) * Self.band(abs(translation.width))
        rect = CGRect(x: full.midX - size.width / 2 + x, y: full.midY - size.height / 2 + Self.band(down), width: size.width, height: size.height)
    }

    private static func band(_ distance: CGFloat) -> CGFloat { distance * 0.6 / (1 + distance / 400) }

    /// How fast the card's centre moves for a finger moving at `speed` after travelling `distance`, the slope of `band`.
    private static func bandSpeed(_ speed: CGFloat, at distance: CGFloat) -> CGFloat { speed * 0.6 / pow(1 + max(0, distance) / 400, 2) }

    private func pull(_ full: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { drag in
                guard !closing else { return }
                if !dismissing {
                    guard !lock.locked, atTop, drag.translation.height > abs(drag.translation.width) else { return }
                    dismissing = true
                    lock.locked = true
                }
                follow(drag.translation, full)
            }
            .onEnded { drag in
                guard dismissing else { return }
                dismissing = false
                let velocity = Self.bandSpeed(drag.velocity.height, at: drag.translation.height)
                if drag.translation.height > 110 || drag.predictedEndTranslation.height > 320 { shrink(velocity: velocity) } else { settle(velocity: velocity) }
            }
    }

    private func pinch(_ full: CGRect) -> some Gesture {
        MagnifyGesture()
            .onChanged { pinch in
                guard !closing, !lock.locked || dismissing else { return }
                dismissing = true
                let scale = max(0.4, min(1, pinch.magnification))
                rect = CGRect(x: full.midX - full.width * scale / 2, y: full.midY - full.height * scale / 2, width: full.width * scale, height: full.height * scale)
            }
            .onEnded { pinch in
                guard dismissing else { return }
                dismissing = false
                if pinch.magnification < 0.85 { shrink() } else { settle(velocity: 0) }
            }
    }

    @ViewBuilder private func screen(_ size: CGSize, insets: EdgeInsets) -> some View {
        let inner = CGSize(width: size.width - insets.leading - insets.trailing, height: size.height - insets.top - insets.bottom)
        VStack(spacing: 0) {
            header.simultaneousGesture(pull(CGRect(origin: .zero, size: size)))
            if let device {
                if inner.width > inner.height {
                    HStack(spacing: 32) {
                        dial(device, side: min(inner.height - 120, inner.width * 0.5, 600))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        ScrollView { panels(device).padding(.vertical, 8) }
                            .scrollIndicators(.hidden)
                            .scrollDisabled(lock.locked)
                            .frame(width: min(460, inner.width * 0.42))
                    }
                    .padding(.horizontal, 32)
                    .simultaneousGesture(pull(CGRect(origin: .zero, size: size)))
                } else {
                    ScrollView {
                        VStack(spacing: 32) {
                            dial(device, side: min(inner.width - 40, inner.height * 0.56, 600))
                            panels(device).frame(maxWidth: 640)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 40)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDisabled(lock.locked)
                    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top <= 1 } action: { _, top in atTop = top }
                    .simultaneousGesture(pull(CGRect(origin: .zero, size: size)))
                }
            }
        }
        .padding(EdgeInsets(top: insets.top, leading: insets.leading, bottom: 0, trailing: insets.trailing))
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tile?.label ?? device?.name ?? "Thermostat").font(.title3.weight(.medium)).lineLimit(1)
                if let device {
                    Text([device.room == device.name ? nil : device.room, device.actionText].compactMap(\.self).joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                        .animation(Self.calm, value: device.actionText)
                }
            }
            Spacer()
            Button { shrink() } label: {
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
        .contentShape(.rect)
    }

    private var background: some View {
        ZStack {
            Wallpaper(background: app.background, photo: app.photo)
            Rectangle().fill(.regularMaterial)
            if let device { ThermostatGlow(heating: device.heating, cooling: device.cooling, pulse: setter.pulse) }
        }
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
            ThermostatModeRow(device: device, style: .pills(height: 52, text: 16), includeOff: true, spacing: 8) { mode in setter.send(.thermostatMode(mode), device, store) }
            if let error = setter.error { Text(error).font(.footnote).foregroundStyle(.red).transition(.opacity) }
        }
        .animation(Self.calm, value: setter.error)
    }

    @ViewBuilder private func panels(_ device: Entity<Thermostat>) -> some View {
        VStack(spacing: 14) {
            if !device.presets.isEmpty {
                card("Comfort") {
                    FlowChips(items: device.presets.map { ($0, settingName($0)) }, selected: Set([device.preset].compactMap(\.self))) { preset in
                        if preset != device.preset { setter.send(.thermostatPreset(preset), device, store) }
                    }
                    .animation(Self.calm, value: device.preset)
                }
            }
            if device.fanTimer != nil, device.fanModes.contains("on"), FanTimer.rest(device.fanModes) != nil {
                card("Fan") { FanTimerControl(device: device, tint: device.tone ?? .primary) { setter.send($0, device, store) } }
            } else if !device.fanModes.isEmpty {
                card("Fan") {
                    FlowChips(items: device.fanModes.map { ($0, settingName($0)) }, selected: Set([device.fanMode].compactMap(\.self))) { mode in
                        if mode != device.fanMode { setter.send(.thermostatFan(mode), device, store) }
                    }
                    .animation(Self.calm, value: device.fanMode)
                }
            }
            card("History") {
                HStack(spacing: 6) {
                    ForEach([("24h", "Day"), ("7d", "Week"), ("30d", "Month")], id: \.0) { option in
                        ChoiceChip(label: option.1, selected: range == option.0) { range = option.0 }
                    }
                }
                .animation(Self.calm, value: range)
                HStack(alignment: .top, spacing: 8) {
                    stat("Now", device.current)
                    stat("Low", history?.min)
                    stat("Average", history?.average)
                    stat("High", history?.max)
                }
                ZStack {
                    HistoryChart(history: history, tint: device.accent ?? .tile("teal"), format: { "\(Temperature.format(($0 * 10).rounded() / 10))°" })
                        .id(history?.points.first?.t ?? 0)
                        .transition(.opacity)
                }
                .frame(height: 170)
            }
        }
        .animation(Self.calm, value: device.tone)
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

/// The card the tile grows into, drawn from its frame alone, so the surface and the controls always match its size: the
/// surface fades in over the tile in the first stretch of growth, and the controls show once the card is a fifth
/// larger than the tile and stay until it is back within that, both ways.
private struct MorphCard<Surface: View, Screen: View>: View, Animatable {
    var rect: CGRect
    let full: CGRect
    let tile: CGSize
    @ViewBuilder let surface: () -> Surface
    @ViewBuilder let screen: () -> Screen

    init(rect: CGRect, full: CGRect, tile: CGSize, @ViewBuilder surface: @escaping () -> Surface, @ViewBuilder screen: @escaping () -> Screen) {
        self.rect = rect
        self.full = full
        self.tile = tile
        self.surface = surface
        self.screen = screen
    }

    var animatableData: CGRect.AnimatableData {
        get { rect.animatableData }
        set { rect.animatableData = newValue }
    }

    var body: some View {
        let tall = full.height / max(1, tile.height) > full.width / max(1, tile.width)
        let grown = min(1, max(0, tall ? (rect.height - tile.height) / max(1, full.height - tile.height) : (rect.width - tile.width) / max(1, full.width - tile.width)))
        let ratio = tall ? rect.height / max(1, tile.height) : rect.width / max(1, tile.width)
        let radius = Tiles.radius * (1 - grown) + 12 * grown * (rect.width < full.width - 1 ? 1 : 0)
        ZStack(alignment: .top) {
            surface().opacity(min(1, grown / 0.12))
            screen()
                .frame(width: full.width, height: full.height)
                .scaleEffect(rect.width / max(1, full.width), anchor: .top)
                .opacity(max(0.002, min(1, max((ratio - 1.2) / 0.4, (grown - 0.5) / 0.5))))
                .allowsHitTesting(grown > 0.99)
        }
        .frame(width: rect.width, height: rect.height, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .position(x: rect.midX, y: rect.midY)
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
