import SwiftUI

/// A moment across the whole screen: the scene playing the change, then its name and what happened. A light or fan plays
/// on near black like the web's `DeviceMoments`; a door, lock, garage, leak, or ring over the blurred screen like `StateNotices`.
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
                    scene.frame(width: side, height: side)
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

    @ViewBuilder private var scene: some View {
        switch moment.kind {
        case .light: BulbScene(on: moment.on, tint: moment.tint)
        case .fan: FanScene(on: moment.on)
        case .lock: LockScene(locked: !moment.on)
        case .garage: GarageScene(open: moment.on)
        case .door: DoorScene(open: moment.on)
        case .window: WindowScene(open: moment.on)
        case .leak: LeakScene()
        case .doorbell: BellScene()
        }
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

/// Time since a scene appeared, so each part can follow its own keyframes the way the web's motion timelines do. With
/// Reduce Motion the scene shows how it ends, still.
struct SceneClock<Content: View>: View {
    @ViewBuilder var content: (Double) -> Content
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            content(60)
        } else {
            TimelineView(.animation) { context in content(context.date.timeIntervalSince(start)) }
        }
    }
}

/// The value `t` seconds into evenly spaced keyframes lasting `duration`, eased out when asked.
func keyframe(_ t: Double, _ duration: Double, _ values: [Double], easeOut: Bool = false) -> Double {
    guard t > 0, values.count > 1 else { return values.first ?? 0 }
    var progress = min(1, t / duration)
    if easeOut { progress = 1 - pow(1 - progress, 2) }
    let position = progress * Double(values.count - 1)
    let index = min(values.count - 2, Int(position))
    return values[index] + (values[index + 1] - values[index]) * (position - Double(index))
}

/// The beat after a moment opens when its scene flips from the old state to the new one, so it plays the change itself.
let flipDelay = 0.26
