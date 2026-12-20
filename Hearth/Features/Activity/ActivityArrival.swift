import SwiftUI

extension View {
    /// Activity opened from its tile eases in, fading up from just below, rather than cutting straight to it.
    func arriving(_ arrivals: Int) -> some View {
        keyframeAnimator(initialValue: Arrival(), trigger: arrivals) { content, value in
            content.opacity(value.opacity).offset(y: value.rise).scaleEffect(value.scale, anchor: .top)
        } keyframes: { _ in
            KeyframeTrack(\.opacity) {
                LinearKeyframe(0, duration: 0)
                CubicKeyframe(1, duration: 0.32)
            }
            KeyframeTrack(\.rise) {
                LinearKeyframe(22, duration: 0)
                SpringKeyframe(0, duration: 0.5, spring: .smooth(duration: 0.45))
            }
            KeyframeTrack(\.scale) {
                LinearKeyframe(0.985, duration: 0)
                SpringKeyframe(1, duration: 0.5, spring: .smooth(duration: 0.45))
            }
        }
    }
}

private struct Arrival {
    var opacity = 1.0
    var rise: CGFloat = 0
    var scale: CGFloat = 1
}
