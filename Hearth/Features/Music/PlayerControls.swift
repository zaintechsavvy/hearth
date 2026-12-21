import SwiftUI

enum Clock {
    static func string(_ seconds: Double) -> String {
        let whole = max(0, Int(seconds))
        return whole >= 3600 ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60) : String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

extension MusicStore {
    /// Sends `command` and says nothing when it fails: the next reading shows what really happened.
    func act(_ player: Player, _ command: MediaCommand) {
        Task {
            do { try await send(player, command) } catch { Haptics.error() }
        }
    }
}

extension View {
    /// `.sensoryFeedback` that respects the Haptics setting.
    func feedback<T: Equatable>(_ feedback: SensoryFeedback = .impact(weight: .light), trigger: T, when condition: @escaping (T, T) -> Bool = { _, _ in true }) -> some View {
        modifier(Feedback(feedback: feedback, trigger: trigger, condition: condition))
    }
}

private struct Feedback<T: Equatable>: ViewModifier {
    let feedback: SensoryFeedback
    let trigger: T
    let condition: (T, T) -> Bool
    @AppStorage(Haptics.key) private var enabled = true

    func body(content: Content) -> some View {
        content.sensoryFeedback(feedback, trigger: trigger) { old, new in enabled && condition(old, new) }
    }
}

/// Title and artist, or what the player is doing when it plays nothing.
struct TrackText: View {
    let player: Player
    var titleFont: Font = .subheadline.weight(.semibold)
    var detailFont: Font = .footnote
    var titleLines = 1
    var album = false
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        let title = player.title ?? (player.state == "off" && !player.can.play ? "Off" : "Nothing playing")
        let by = player.title == nil ? Speakers.playingOn(player) : [player.artist, album && player.album != player.artist && player.album != player.title ? player.album : nil].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
        VStack(alignment: alignment, spacing: 2) {
            Text(title).font(titleFont).lineLimit(titleLines)
            if !by.isEmpty { Text(by).font(detailFont).foregroundStyle(.secondary).lineLimit(1) }
        }
        .multilineTextAlignment(alignment == .center ? .center : .leading)
        .contentTransition(.opacity)
        .animation(.smooth, value: player.title)
    }
}

/// The thin rail along a tile, moving while it plays.
struct ProgressRail: View {
    let player: Player
    var tint: Color = .primary

    var body: some View {
        TimelineView(.periodic(from: .now, by: player.playing ? 0.25 : 60)) { context in
            let fraction = player.duration.flatMap { duration in player.livePosition(at: context.date).map { duration > 0 ? $0 / duration : 0 } } ?? 0
            GeometryReader { proxy in
                Capsule().fill(tint.opacity(0.15))
                    .overlay(alignment: .leading) { Capsule().fill(tint.opacity(0.75)).frame(width: proxy.size.width * min(1, max(0, fraction))) }
            }
            .frame(height: 3)
        }
        .accessibilityHidden(true)
    }
}

/// The rail with elapsed and remaining time; where the player allows it, a drag along it moves through the track.
struct Timeline: View {
    let player: Player
    var compact = false
    @Environment(MusicStore.self) private var music
    @State private var scrub: Double?
    @State private var held: (position: Double, until: Date)?

    var body: some View {
        TimelineView(.periodic(from: .now, by: player.playing ? 0.5 : 60)) { context in
            let duration = player.duration ?? 0
            let live = held.flatMap { $0.until > context.date ? $0.position : nil } ?? player.livePosition(at: context.date) ?? 0
            let shown = scrub ?? live
            let fraction = duration > 0 ? min(1, max(0, shown / duration)) : 0
            VStack(spacing: compact ? 4 : 8) {
                GeometryReader { proxy in
                    let height: CGFloat = scrub == nil ? (compact ? 4 : 6) : (compact ? 8 : 12)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.14))
                        Capsule().fill(Color.primary.opacity(scrub == nil ? 0.7 : 0.9)).frame(width: max(height, proxy.size.width * fraction))
                    }
                    .frame(height: height)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(seekable ? DragGesture(minimumDistance: 0)
                        .onChanged { drag in scrub = min(1, max(0, drag.location.x / proxy.size.width)) * duration }
                        .onEnded { drag in
                            let target = min(1, max(0, drag.location.x / proxy.size.width)) * duration
                            held = (target, Date().addingTimeInterval(2))
                            scrub = nil
                            music.act(player, .seek(target))
                        } : nil)
                    .animation(.spring(response: 0.3, dampingFraction: 0.8), value: scrub == nil)
                }
                .frame(height: compact ? 12 : 20)
                .feedback(.selection, trigger: scrub.map { duration > 0 ? Int($0 / duration * 20) : 0 }) { $0 != nil && $1 != nil }
                HStack {
                    Text(Clock.string(shown))
                    Spacer()
                    Text("−" + Clock.string(duration - shown))
                }
                .font((compact ? Font.caption2 : .caption).monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
            }
            .opacity(duration > 0 ? 1 : 0.4)
            .accessibilityElement()
            .accessibilityLabel("Position in track")
            .accessibilityValue("\(Clock.string(shown)) of \(Clock.string(duration))")
            .accessibilityAdjustableAction { direction in
                guard seekable else { return }
                music.act(player, .seek(min(duration, max(0, live + (direction == .increment ? 10 : -10)))))
            }
        }
    }

    private var seekable: Bool { player.can.seek && (player.duration ?? 0) > 0 && player.position != nil }
}

/// The transport: `bar` keeps play and next, and `mini` adds previous. With `onSkip`, ten seconds back and forward sit
/// either side of previous and next. `full` is previous, play and next alone, as bare glyphs spread evenly, for the open
/// player, and `even` is the same at a tile's size.
struct Transport: View {
    enum Size { case bar, mini, even, full }

    let player: Player
    var size: Size
    var onSkip: ((SeekSide) -> Void)?
    @Environment(MusicStore.self) private var music
    @State private var taps: [String: Int] = [:]

    var body: some View {
        Group {
            if size == .full || size == .even { spread } else { row }
        }
        .buttonStyle(.plain)
        .feedback(trigger: taps)
    }

    private var spread: some View {
        let full = size == .full
        return HStack(spacing: 0) {
            button("backward.fill", font: .system(size: full ? 30 : 20), label: "Previous") { music.act(player, .previous) }
                .disabled(!player.can.previous)
            Button {
                press(player.playing ? "pause" : "play")
                music.act(player, player.playing ? .pause : .play)
            } label: {
                Image(systemName: player.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: full ? 40 : 28))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(maxWidth: .infinity, minHeight: full ? 64 : 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(player.playing ? "Pause" : "Play")
            button("forward.fill", font: .system(size: full ? 30 : 20), label: "Next") { music.act(player, .next) }
                .disabled(!player.can.next)
        }
        .frame(maxWidth: full ? 320 : nil)
    }

    private var row: some View {
        HStack(spacing: 0) {
            if let onSkip, size != .bar {
                button("gobackward.10", font: .system(size: 16, weight: .medium), label: "Back 10 seconds") { onSkip(.back) }
                Spacer(minLength: 0)
            }
            if player.can.previous, size != .bar {
                button("backward.end.fill", font: .system(size: 18), label: "Previous") { music.act(player, .previous) }
                Spacer(minLength: 0)
            }
            play
            if player.can.next {
                Spacer(minLength: 0)
                button("forward.end.fill", font: .system(size: 18), label: "Next") { music.act(player, .next) }
            }
            if let onSkip, size != .bar {
                Spacer(minLength: 0)
                button("goforward.10", font: .system(size: 16, weight: .medium), label: "Forward 10 seconds") { onSkip(.forward) }
            }
        }
        .fixedSize(horizontal: size == .bar, vertical: false)
    }

    private func press(_ symbol: String) { taps[symbol, default: 0] += 1 }

    private var play: some View {
        let side: CGFloat = size == .mini ? 42 : 40
        return Button {
            press("play")
            music.act(player, player.playing ? .pause : .play)
        } label: {
            Image(systemName: player.playing ? "pause.fill" : "play.fill")
                .font(.system(size: side * 0.4))
                .foregroundStyle(Color(uiColor: .systemBackground))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: side, height: side)
                .background(Color(uiColor: .label), in: .circle)
                .shadow(color: .black.opacity(0.1), radius: 6, y: 3)
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(player.playing ? "Pause" : "Play")
    }

    private func button(_ symbol: String, font: Font, label: String, action: @escaping () -> Void) -> some View {
        Button {
            press(symbol)
            action()
        } label: {
            Image(systemName: symbol)
                .font(font)
                .symbolEffect(.bounce.down, options: .speed(1.5), value: taps[symbol, default: 0])
                .frame(maxWidth: size == .full || size == .even ? .infinity : nil)
                .frame(minWidth: 34, minHeight: size == .full ? 64 : size == .even ? 44 : 34)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

/// Volume, dragged directly; the player hears the level once the finger lifts.
struct VolumeSlider: View {
    let player: Player
    @Environment(MusicStore.self) private var music

    var body: some View {
        LevelSlider(value: player.muted == true ? 0 : player.volume ?? 0) { level in
            if player.muted == true, level > 0 { music.act(player, .mute(false)) }
            try? await music.send(player, .volume(level))
        }
    }
}

/// A level from 0 to 100, dragged directly; `onCommit` hears it once the finger lifts.
struct LevelSlider: View {
    let value: Double
    var label = "Volume"
    let onCommit: (Double) async -> Void
    @State private var draft: Double?

    var body: some View {
        let value = draft ?? value
        HStack(spacing: 12) {
            Image(systemName: value == 0 ? "speaker.slash.fill" : "speaker.fill").frame(width: 22)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.14))
                    Capsule().fill(Color.primary.opacity(0.7)).frame(width: proxy.size.width * value / 100)
                }
                .frame(height: draft == nil ? 6 : 10)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let fraction = min(1, max(0, drag.location.x / proxy.size.width))
                        draft = (fraction * 100).rounded()
                    }
                    .onEnded { _ in
                        guard let level = draft else { return }
                        Task {
                            await onCommit(level)
                            try? await Task.sleep(for: .seconds(1.2))
                            draft = nil
                        }
                    })
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: draft == nil)
            }
            .frame(height: 24)
            .feedback(.selection, trigger: draft.map { Int($0 / 10) }) { $0 != nil && $1 != nil }
            Image(systemName: "speaker.wave.3.fill").frame(width: 28)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(value))%")
        .accessibilityAdjustableAction { direction in
            let level = min(100, max(0, value + (direction == .increment ? 10 : -10)))
            Task { await onCommit(level) }
        }
    }
}

/// Seeking ten seconds at a time from double taps and the skip buttons, all adding to one streak, as `use-seek-taps.ts`.
@MainActor
@Observable
final class SeekController {
    struct Flash: Equatable {
        var side: SeekSide
        var label: String
        var key: Int
    }

    private(set) var flash: Flash?
    @ObservationIgnored private var taps: SeekTaps?
    @ObservationIgnored private var single: Task<Void, Never>?
    @ObservationIgnored private var clear: Task<Void, Never>?
    @ObservationIgnored private var count = 0

    static func seekable(_ player: Player) -> Bool { player.can.seek && (player.duration ?? 0) > 0 && player.position != nil }

    /// A tap on one side: the second of a pair seeks, and a lone tap runs `onSingle` a moment later.
    func tap(_ side: SeekSide, player: Player, music: MusicStore, immediate: Bool = false, onSingle: (() -> Void)? = nil) {
        single?.cancel()
        guard Self.seekable(player), let duration = player.duration else { onSingle?(); return }
        let next = SeekTaps.next(taps, side: side, position: player.livePosition() ?? 0, immediate: immediate)
        taps = next
        guard next.streak > 0 else {
            if let onSingle {
                single = Task {
                    try? await Task.sleep(for: .seconds(SeekTaps.doubleTap))
                    if !Task.isCancelled { onSingle() }
                }
            }
            return
        }
        count += 1
        flash = Flash(side: next.side, label: next.label, key: count)
        clear?.cancel()
        clear = Task {
            try? await Task.sleep(for: .seconds(SeekTaps.streakWindow + 0.15))
            if !Task.isCancelled { flash = nil }
        }
        Task { try? await music.send(player, .seek(next.target(duration))) }
    }
}

/// The chevrons and running total on the side a seek went.
struct SeekFlash: View {
    let flash: SeekController.Flash?
    var onCover = true

    var body: some View {
        GeometryReader { proxy in
            if let flash {
                let back = flash.side == .back
                VStack(spacing: 6) {
                    Image(systemName: back ? "chevron.backward.2" : "chevron.forward.2").font(.system(size: 26, weight: .bold))
                    Text(flash.label).font(.headline.monospacedDigit()).contentTransition(.numericText())
                }
                .foregroundStyle(onCover ? Color.white : .primary)
                .shadow(color: .black.opacity(onCover ? 0.35 : 0), radius: 6)
                .frame(width: proxy.size.width / 2, height: proxy.size.height)
                .background {
                    if onCover {
                        LinearGradient(colors: [.black.opacity(0.32), .clear], startPoint: back ? .leading : .trailing, endPoint: back ? .trailing : .leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: back ? .leading : .trailing)
                .transition(.opacity)
                .animation(.smooth(duration: 0.2), value: flash.label)
            }
        }
        .animation(.smooth(duration: 0.18), value: flash?.side)
        .animation(.smooth(duration: 0.18), value: flash == nil)
        .feedback(.selection, trigger: flash?.key) { $1 != nil }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
