import SwiftUI

/// A moment across the whole screen: the device's symbol playing the change, then its name and what happened. A light or
/// fan plays on near black; a door, lock, garage, leak, or ring over the blurred screen.
struct MomentView: View {
    let moment: WallMoment
    let brightness: Double

    var body: some View {
        let device = moment.kind == .light || moment.kind == .fan
        GeometryReader { proxy in
            let side = min(ClockWords.clamp(200, min(proxy.size.width, proxy.size.height) * 0.42, 380), proxy.size.height * 0.5)
            ZStack {
                if device {
                    RadialGradient(colors: [OKLCH(0.13, 0.006, 250).color, OKLCH(0.05, 0.004, 250).color], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: max(proxy.size.width, proxy.size.height) * 0.7)
                } else {
                    Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                    (moment.kind == .leak && moment.on ? OKLCH(0.16, 0.04, 25, 0.92) : OKLCH(0.09, 0.003, 260, 0.9)).color
                }
                VStack(spacing: ClockWords.clamp(24, proxy.size.height * 0.05, 48)) {
                    MomentSymbol(moment: moment, size: side)
                    Caption(moment: moment)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .opacity(brightness)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Tap to close")
    }
}

/// The device's symbol in the state before the change, switching to the new one a beat after the moment opens. A fan
/// spins, a doorbell rings, and a leak pulses for as long as the moment shows.
private struct MomentSymbol: View {
    let moment: WallMoment
    let size: CGFloat
    @State private var on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(moment: WallMoment, size: CGFloat) {
        self.moment = moment
        self.size = size
        _on = State(initialValue: !moment.on)
    }

    private var symbol: String {
        switch moment.kind {
        case .light: on ? "lightbulb.max.fill" : "lightbulb"
        case .fan: on ? "fan.fill" : "fan"
        case .lock: on ? "lock.open.fill" : "lock.fill"
        case .garage: on ? "door.garage.open" : "door.garage.closed"
        case .door: on ? "door.left.hand.open" : "door.left.hand.closed"
        case .window: on ? "window.vertical.open" : "window.vertical.closed"
        case .leak: on ? "drop.fill" : "drop"
        case .doorbell: on ? "bell.and.waves.left.and.right.fill" : "bell.fill"
        }
    }

    private var color: Color {
        switch moment.kind {
        case .light: on ? moment.tint ?? OKLCH(0.82, 0.15, 86).color : OKLCH(0.45, 0, 0).color
        case .leak: OKLCH(0.8, 0.1, 230).color
        case .doorbell: OKLCH(0.82, 0.15, 86).color
        default: OKLCH(0.92, 0, 0).color
        }
    }

    var body: some View {
        let moving = on && !reduceMotion
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .light))
            .foregroundStyle(color)
            .contentTransition(.symbolEffect(.replace.magic(fallback: .replace)))
            .symbolEffect(.bounce, value: moment.kind == .light && moving)
            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: moment.kind == .fan && moving)
            .symbolEffect(.wiggle, options: .repeat(.continuous), isActive: moment.kind == .doorbell && moving)
            .symbolEffect(.pulse, options: .repeat(.continuous), isActive: moment.kind == .leak && on)
            .frame(width: size, height: size)
            .task {
                if !reduceMotion { try? await Task.sleep(for: .seconds(flipDelay)) }
                withAnimation(.smooth) { on = moment.on }
            }
            .accessibilityHidden(true)
    }
}

private struct Caption: View {
    let moment: WallMoment
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            Text(moment.title)
                .font(.system(size: 44, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
            HStack(spacing: 8) {
                if moment.kind != .light && moment.kind != .fan {
                    Circle().fill(moment.kind == .leak && moment.on ? OKLCH(0.68, 0.19, 25).color : moment.on ? OKLCH(0.82, 0.15, 86).color : OKLCH(0.78, 0.12, 150).color).frame(width: 8, height: 8)
                }
                Text(moment.detail).font(.title3).foregroundStyle(OKLCH(0.78, 0, 0).color)
            }
        }
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 32)
        .opacity(shown ? 1 : 0)
        .offset(y: shown || reduceMotion ? 0 : 12)
        .onAppear { withAnimation(.easeOut(duration: 0.4).delay(0.45)) { shown = true } }
    }
}

/// The beat after a moment opens when its symbol flips from the old state to the new one, so it plays the change itself.
private let flipDelay = 0.26
