import SwiftUI

/// A drag that sets a level. One that starts on `track`, a vertical slider in the view's own space, and moves along it
/// claims the touch at once; anywhere on the view, one that moves mostly sideways does. Anything else, and a flick,
/// fails at once, and the scroll view, which waits for it, scrolls the page; a touch that never moves leaves taps and
/// holds alone.
struct LevelPan: UIGestureRecognizerRepresentable {
    enum Axis { case horizontal, vertical }

    static let flick: CGFloat = 900

    var enabled = true
    var track: CGRect?
    var changed: (Axis, CGSize) -> Void
    var ended: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(converter: converter) }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        recognizer.isEnabled = enabled
        context.coordinator.track = track
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            let moved = recognizer.translation(in: recognizer.view)
            changed(context.coordinator.axis, CGSize(width: moved.x, height: moved.y))
        case .ended:
            ended()
        case .cancelled:
            Task { ended() }
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let converter: CoordinateSpaceConverter
        var track: CGRect?
        var axis = Axis.horizontal

        init(converter: CoordinateSpaceConverter) { self.converter = converter }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let moved = pan.translation(in: pan.view)
            let speed = pan.velocity(in: pan.view)
            let still = moved == .zero
            let x = still ? speed.x : moved.x, y = still ? speed.y : moved.y
            if abs(x) > abs(y) * 1.2 {
                axis = .horizontal
                return true
            }
            let now = converter.location(in: .local), offset = converter.translation(in: .local) ?? .zero
            guard let track, track.contains(CGPoint(x: now.x - offset.x, y: now.y - offset.y)), abs(speed.y) < LevelPan.flick else { return false }
            axis = .vertical
            return true
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView && other is UIPanGestureRecognizer
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            !(other.view is UIScrollView)
        }
    }
}
