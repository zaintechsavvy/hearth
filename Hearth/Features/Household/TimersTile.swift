import SwiftUI

/// Named timers that run on the server, so every screen counts down together. One fills the tile as a dial, a few sit
/// side by side in their own colours, more become rows. With none running, it offers one-tap starts.
struct TimersTile: View {
    let tile: Tile
    let timers: [(item: WidgetItem, data: HouseTimer)]
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open

    static let quick: [Double] = [1, 5, 10, 15, 30]

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: !timers.contains { $0.data.endsAt != nil })) { context in
            let now = context.date
            let shown = Array(timers.sorted { $0.data.remaining(now) < $1.data.remaining(now) }.prefix(tile.size == TileSize(2, 1) ? 1 : tile.size == TileSize(2, 2) ? 3 : 6))
            VStack(alignment: .leading, spacing: 8) {
                if tile.size.rows > 1 {
                    HStack {
                        Text(tile.label ?? "Timers").font(.subheadline.weight(.medium))
                        Spacer()
                        if !shown.isEmpty { Button { open(tile.id) } label: { Image(systemName: "plus").font(.subheadline.weight(.medium)) }.buttonStyle(.plain).accessibilityLabel("New timer") }
                    }
                }
                if shown.isEmpty {
                    quickStarts
                } else if shown.count == 1, tile.size != TileSize(2, 1) {
                    TimerDial(timer: shown[0], now: now, large: true, colored: false)
                } else if shown.count <= (tile.size == TileSize(4, 2) ? 4 : tile.size == TileSize(2, 2) ? 2 : 0) {
                    HStack(spacing: 8) { ForEach(shown, id: \.item.id) { TimerDial(timer: $0, now: now, large: false, colored: true, color: color($0, shown)) } }
                } else {
                    VStack(spacing: 6) { ForEach(shown, id: \.item.id) { TimerRow(timer: $0, now: now, color: shown.count > 1 ? color($0, shown) : nil, compact: tile.size.rows == 1) } }
                    Spacer(minLength: 0)
                }
            }
            .padding(tile.size.rows == 1 ? 12 : 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .householdSurface(tile)
        }
    }

    private func color(_ timer: (item: WidgetItem, data: HouseTimer), _ shown: [(item: WidgetItem, data: HouseTimer)]) -> Color {
        let order = shown.sorted { ($0.item.createdAt ?? "~", $0.item.id) < ($1.item.createdAt ?? "~", $1.item.id) }
        return Color(hex: HouseTimer.colors[(order.firstIndex { $0.item.id == timer.item.id } ?? 0) % HouseTimer.colors.count])
    }

    /// The household's presets, then plain lengths, then a new timer: one row on a short or wide tile, otherwise three
    /// columns sharing the tile's height, as the web lays them out.
    private var quickStarts: some View {
        let short = tile.size.rows == 1
        let presets = Array(((tile.options.presets ?? []).map { ($0.label as String?, $0.minutes) } + Self.quick.map { (nil as String?, $0) }).prefix(short ? 3 : 5))
        let columns = short || tile.size.columns >= 4 ? presets.count + 1 : 3
        return Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(Array(stride(from: 0, through: presets.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(start..<min(start + columns, presets.count + 1), id: \.self) { index in
                        if index < presets.count {
                            quickButton(presets[index].0, presets[index].1)
                        } else {
                            Button { open(tile.id) } label: { quickCell { Image(systemName: "plus").font(.system(size: 20, weight: .light)) } }
                                .buttonStyle(.plain)
                                .accessibilityLabel("New timer")
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func quickButton(_ label: String?, _ minutes: Double) -> some View {
        Button {
            Haptics.tap()
            Task { try? await store.perform("saveWidgetItem", "timer", JSONValue(HouseTimer.quick(minutes, label: label))) }
        } label: {
            quickCell {
                VStack(spacing: 2) {
                    Text(label ?? "\(Int(minutes))").font(label == nil ? .title3.weight(.medium) : .subheadline.weight(.medium)).monospacedDigit().lineLimit(1)
                    Text(label == nil ? "min" : HouseTimer.spoken(minutes * 60_000)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label.map { "Start \($0)" } ?? "Start a \(Int(minutes)) minute timer")
    }

    private func quickCell(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 88)
            .background(Color.gray.opacity(0.07), in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect(cornerRadius: 18))
    }
}

/// A timer's state and the press its main button makes.
struct TimerState {
    let left: Double
    let running: Bool
    let done: Bool
    let fraction: Double
    let partial: Bool
    let press: String

    init(_ timer: HouseTimer, _ now: Date) {
        left = timer.remaining(now)
        running = timer.endsAt != nil
        done = running && left == 0
        fraction = timer.durationMs > 0 ? left / Double(timer.durationMs) : 0
        partial = !running && Int(left) != timer.durationMs
        press = done ? "restart" : running ? "pause" : "start"
    }

    var symbol: String { done ? "arrow.counterclockwise" : running ? "pause.fill" : "play.fill" }
}

struct TimerControls: View {
    let timer: (item: WidgetItem, data: HouseTimer)
    let state: TimerState
    var plusOne = true
    var main = false
    @Environment(HomeStore.self) private var store

    var body: some View {
        HStack(spacing: 6) {
            if main { button(state.symbol, "\(state.press.capitalized) \(timer.data.label)", prominent: true) { control(["action": .string(state.press)]) } }
            if plusOne, !state.done { button(nil, "Add a minute to \(timer.data.label)") { control(["action": "add", "ms": 60_000]) } }
            if state.partial { button("arrow.counterclockwise", "Reset \(timer.data.label)") { control(["action": "reset"]) } }
            button("xmark", "Remove \(timer.data.label)") { Task { try? await store.perform("deleteWidgetItem", .string(timer.item.id)) } }
        }
    }

    private func control(_ press: JSONValue) {
        Haptics.tap()
        Task { try? await store.perform("controlTimer", .string(timer.item.id), press) }
    }

    private func button(_ symbol: String?, _ label: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group { if let symbol { Image(systemName: symbol) } else { Text("+1").monospacedDigit() } }
                .font(.system(size: prominent ? 16 : 13, weight: .medium))
                .frame(width: prominent ? 44 : 32, height: prominent ? 44 : 32)
                .foregroundStyle(prominent ? Color(uiColor: .systemBackground) : .primary)
                .background(Circle().fill(prominent ? Color.primary : Color.primary.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct TimerRing: View {
    let fraction: Double
    var color: Color = .tile("orange")
    var width: CGFloat = 6

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.1), lineWidth: width)
            Circle().trim(from: 0, to: max(0, min(1, fraction))).stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.5), value: fraction)
        }
    }
}

struct TimerDial: View {
    let timer: (item: WidgetItem, data: HouseTimer)
    let now: Date
    let large: Bool
    let colored: Bool
    var color: Color = .tile("orange")
    @Environment(HomeStore.self) private var store

    var body: some View {
        let state = TimerState(timer.data, now)
        let content = VStack(spacing: 6) {
            ZStack {
                TimerRing(fraction: state.fraction, color: state.done ? .tile("rose") : color, width: large ? 7 : 5)
                VStack(spacing: 0) {
                    Text(state.done ? "Done" : HouseTimer.clock(state.left)).font(.system(size: large ? 26 : 17, weight: .medium)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                    Text(timer.data.label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                .padding(10)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxHeight: .infinity)
            .contentShape(Circle())
            .onTapGesture { if !large { control(state.press) } }
            TimerControls(timer: timer, state: state, plusOne: true, main: large)
        }
        content.frame(maxWidth: .infinity).symbolEffect(.pulse, isActive: state.done)
    }

    private func control(_ press: String) {
        Haptics.tap()
        Task { try? await store.perform("controlTimer", .string(timer.item.id), ["action": .string(press)]) }
    }
}

struct TimerRow: View {
    let timer: (item: WidgetItem, data: HouseTimer)
    let now: Date
    var color: Color?
    var compact = false
    @Environment(HomeStore.self) private var store

    var body: some View {
        let state = TimerState(timer.data, now)
        HStack(spacing: 10) {
            Button {
                Haptics.tap()
                Task { try? await store.perform("controlTimer", .string(timer.item.id), ["action": .string(state.press)]) }
            } label: {
                ZStack {
                    TimerRing(fraction: state.fraction, color: state.done ? .tile("rose") : color ?? .tile("orange"), width: 3.5)
                    Image(systemName: state.symbol).font(.system(size: 12, weight: .medium))
                }
                .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(state.press.capitalized) \(timer.data.label)")
            VStack(alignment: .leading, spacing: 0) {
                Text(state.done ? "Done" : HouseTimer.clock(state.left)).font(.headline.weight(.medium)).monospacedDigit().contentTransition(.numericText())
                Text(timer.data.label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            TimerControls(timer: timer, state: state, plusOne: !compact)
        }
        .foregroundStyle(state.done ? Color.tile("rose") : .primary)
    }
}

struct TimersSheet: View {
    let tile: Tile
    let timers: [(item: WidgetItem, data: HouseTimer)]
    @State private var label = ""
    @State private var minutes = 10
    @State private var seconds = 0
    @State private var start = true

    var body: some View {
        if !timers.isEmpty {
            FieldBox(label: "Running") {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    VStack(spacing: 10) { ForEach(timers, id: \.item.id) { TimerRow(timer: $0, now: context.date) } }
                }
                .padding(14)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
            }
        }
        FieldBox(label: "New timer") {
            SingleItemForm(kind: "timer", tile: tile, item: nil, initial: draft, submitLabel: start ? "Start timer" : "Add timer") { _ in
                InputField(label: "Name", text: $label, prompt: "Pasta, laundry, homework", limit: 30)
                FieldBox(label: "Length") {
                    ChipFlow {
                        ForEach([1, 3, 5, 10, 15, 20, 30, 45, 60], id: \.self) { value in
                            Chip(title: "\(value) min", on: minutes == value && seconds == 0) { minutes = value; seconds = 0 }
                        }
                    }
                }
                HStack {
                    Stepper("\(minutes) min", value: $minutes, in: 0...1440)
                    Stepper("\(seconds) sec", value: $seconds, in: 0...59, step: 5)
                }
                .font(.subheadline.monospacedDigit())
                Toggle("Start now", isOn: $start).font(.subheadline)
            } onSaved: {
                label = ""
            }
        }
    }

    private var draft: HouseTimer {
        let ms = max(1000, (minutes * 60 + seconds) * 1000)
        return HouseTimer(label: label.trimmingCharacters(in: .whitespaces).isEmpty ? "\(minutes) min" : label, durationMs: ms, endsAt: start ? ISO8601.string(Date().addingTimeInterval(Double(ms) / 1000)) : nil, remainingMs: ms)
    }
}
