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
        Haptics.tap()
        Task {
            do { try await send(player, command) } catch { Haptics.error() }
        }
    }
}

/// Title and artist, or what the player is doing when it plays nothing.
struct TrackText: View {
    let player: Player
    var titleFont: Font = .subheadline.weight(.semibold)
    var detailFont: Font = .footnote
    var album = false
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        let title = player.title ?? (player.state == "off" && !player.can.play ? "Off" : "Nothing playing")
        let by = player.title == nil ? Speakers.playingOn(player) : [player.artist, album && player.album != player.artist && player.album != player.title ? player.album : nil].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
        VStack(alignment: alignment, spacing: 2) {
            Text(title).font(titleFont).lineLimit(1)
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
        TimelineView(.periodic(from: .now, by: player.playing ? 1 : 60)) { context in
            let fraction = player.duration.flatMap { duration in player.livePosition(at: context.date).map { duration > 0 ? $0 / duration : 0 } } ?? 0
            GeometryReader { proxy in
                Capsule().fill(tint.opacity(0.15))
                    .overlay(alignment: .leading) { Capsule().fill(tint.opacity(0.75)).frame(width: proxy.size.width * min(1, max(0, fraction))) }
            }
            .frame(height: 3)
            .animation(.linear(duration: 1), value: fraction)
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

/// The transport: `bar` keeps play and next, `mini` adds previous, and `large` adds shuffle and repeat. With `onSkip`,
/// ten seconds back and forward sit either side of previous and next.
struct Transport: View {
    enum Size { case bar, mini, large }

    let player: Player
    var size: Size
    var onSkip: ((SeekSide) -> Void)?
    @Environment(MusicStore.self) private var music

    var body: some View {
        let large = size == .large
        return HStack(spacing: 0) {
            if large, player.can.shuffle {
                mode("shuffle", on: player.shuffle == true, label: "Shuffle") { music.act(player, .shuffle(player.shuffle != true)) }
                Spacer(minLength: 0)
            }
            if let onSkip, size != .bar {
                button("gobackward.10", font: skipFont, label: "Back 10 seconds") { onSkip(.back) }
                Spacer(minLength: 0)
            }
            if player.can.previous, size != .bar {
                button("backward.end.fill", font: sideFont, label: "Previous") { music.act(player, .previous) }
                Spacer(minLength: 0)
            }
            play
            if player.can.next {
                Spacer(minLength: 0)
                button("forward.end.fill", font: sideFont, label: "Next") { music.act(player, .next) }
            }
            if let onSkip, size != .bar {
                Spacer(minLength: 0)
                button("goforward.10", font: skipFont, label: "Forward 10 seconds") { onSkip(.forward) }
            }
            if large, player.can.repeat {
                Spacer(minLength: 0)
                let repeatMode = player.repeat ?? .off
                mode(repeatMode == .one ? "repeat.1" : "repeat", on: repeatMode != .off, label: repeatMode == .off ? "Repeat" : repeatMode == .all ? "Repeating all" : "Repeating this track") {
                    music.act(player, .repeat(repeatMode.next))
                }
            }
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: size == .bar, vertical: false)
    }

    private var sideFont: Font { size == .large ? .system(size: 30) : .system(size: 18) }
    private var skipFont: Font { size == .large ? .system(size: 24, weight: .medium) : .system(size: 16, weight: .medium) }

    private var play: some View {
        let side: CGFloat = size == .large ? 76 : size == .mini ? 42 : 40
        return Button {
            music.act(player, player.playing ? .pause : .play)
        } label: {
            Image(systemName: player.playing ? "pause.fill" : "play.fill")
                .font(.system(size: side * 0.4))
                .foregroundStyle(Color(uiColor: .systemBackground))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: side, height: side)
                .background(Color(uiColor: .label), in: .circle)
                .shadow(color: .black.opacity(size == .large ? 0.18 : 0.1), radius: size == .large ? 12 : 6, y: size == .large ? 6 : 3)
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(player.playing ? "Pause" : "Play")
    }

    private func button(_ symbol: String, font: Font, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(font).frame(minWidth: size == .large ? 48 : 34, minHeight: size == .large ? 48 : 34).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func mode(_ symbol: String, on: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(on ? Color.primary : .secondary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.primary.opacity(on ? 0.14 : 0)))
                .contentShape(.circle)
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Volume, dragged directly; the player hears the level once the finger lifts.
struct VolumeSlider: View {
    let player: Player
    @Environment(MusicStore.self) private var music
    @State private var draft: Double?

    var body: some View {
        let value = draft ?? (player.muted == true ? 0 : player.volume ?? 0)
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
                        let next = (min(1, max(0, drag.location.x / proxy.size.width)) * 100).rounded()
                        if Int(next / 10) != Int(value / 10) { Haptics.tick() }
                        draft = next
                    }
                    .onEnded { _ in
                        guard let level = draft else { return }
                        if player.muted == true, level > 0 { music.act(player, .mute(false)) }
                        Task {
                            try? await music.send(player, .volume(level))
                            try? await Task.sleep(for: .seconds(1.2))
                            draft = nil
                        }
                    })
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: draft == nil)
            }
            .frame(height: 24)
            Image(systemName: "speaker.wave.3.fill").frame(width: 28)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int(value))%")
        .accessibilityAdjustableAction { direction in music.act(player, .volume(min(100, max(0, value + (direction == .increment ? 10 : -10))))) }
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
        Haptics.tick()
        Task { try? await music.send(player, .seek(next.target(duration))) }
    }
}

/// The ripple, chevrons, and running total on the side a seek went.
struct SeekFlash: View {
    let flash: SeekController.Flash?
    var onCover = true

    var body: some View {
        GeometryReader { proxy in
            if let flash {
                let back = flash.side == .back
                ZStack {
                    Ripple(key: flash.key, tint: onCover ? .white : .primary)
                    VStack(spacing: 6) {
                        Image(systemName: back ? "chevron.backward.2" : "chevron.forward.2").font(.system(size: 26, weight: .bold))
                        Text(flash.label).font(.headline.monospacedDigit()).contentTransition(.numericText())
                    }
                    .foregroundStyle(onCover ? Color.white : .primary)
                    .shadow(color: .black.opacity(onCover ? 0.35 : 0), radius: 6)
                }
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
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct Ripple: View {
    let key: Int
    let tint: Color
    @State private var grown = false

    var body: some View {
        Circle()
            .fill(tint.opacity(grown ? 0 : 0.28))
            .scaleEffect(grown ? 1.6 : 0.2)
            .onAppear { withAnimation(.easeOut(duration: 0.55)) { grown = true } }
            .onChange(of: key) {
                grown = false
                withAnimation(.easeOut(duration: 0.55)) { grown = true }
            }
    }
}
