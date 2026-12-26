import SwiftUI

/// Picks up from the system launch screen, whose `LaunchBackground` and centred `LaunchMark` its first frame repeats exactly,
/// then draws the mark in and bursts it open as a mark-shaped window onto the app, which settles from `contentScale` to 1.
struct HearthSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var contentScale: CGFloat
    @State private var markScale: CGFloat = 1
    @State private var bursting = false
    let onFinish: () -> Void

    /// The radius, in points, of the largest circle about the mark's centre that fits inside `LaunchMarkSilhouette`.
    private static let markInnerRadius: CGFloat = 30
    private static let burst = Animation.timingCurve(0.6, 0, 0.9, 0.6, duration: 0.4)

    var body: some View {
        GeometryReader { geometry in
            let cover = 1.1 * hypot(geometry.size.width, geometry.size.height) / 2 / Self.markInnerRadius
            Color("LaunchBackground")
                .mask {
                    Rectangle()
                        .overlay {
                            if bursting { Image("LaunchMarkSilhouette").scaleEffect(markScale).blendMode(.destinationOut) }
                        }
                        .compositingGroup()
                }
                .overlay {
                    if !bursting { Image("LaunchMark").scaleEffect(markScale) }
                }
                .task { await run(cover: cover) }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func run(cover: CGFloat) async {
        guard !reduceMotion else {
            contentScale = 1
            withAnimation(.easeOut(duration: 0.25)) { onFinish() }
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        await animate(.easeInOut(duration: 0.2)) { markScale = 0.88 }
        bursting = true
        await animate(Self.burst) {
            markScale = cover
            contentScale = 1
        }
        onFinish()
    }

    private func animate(_ animation: Animation, _ body: () -> Void) async {
        await withCheckedContinuation { done in
            withAnimation(animation, body) { done.resume() }
        }
    }
}
