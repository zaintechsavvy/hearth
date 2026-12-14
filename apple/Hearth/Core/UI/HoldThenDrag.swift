import SwiftUI

/// A finger held still for `duration` that then follows the finger, on UIKit's long press. Until the hold completes it
/// claims nothing, so a swipe that starts on it scrolls the page, which a SwiftUI long press sequenced before a drag
/// blocks from the first touch. A level's pan that has begun, or whose finger rested on its track and then moved, keeps
/// the touch.
struct HoldThenDrag: UIGestureRecognizerRepresentable {
    struct Value {
        var location: CGPoint
        var global: CGPoint
        var translation: CGSize
    }

    var duration: TimeInterval
    var enabled = true
    var changed: (Value) -> Void
    var ended: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.minimumPressDuration = duration
        recognizer.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let point = context.converter.location(in: .global)
        switch recognizer.state {
        case .began, .changed:
            if recognizer.state == .began { context.coordinator.start = point }
            let start = context.coordinator.start
            changed(Value(location: context.converter.localLocation, global: point, translation: CGSize(width: point.x - start.x, height: point.y - start.y)))
        case .ended:
            ended()
        case .cancelled:
            // Turning the recognizer off mid-touch cancels it inside a view update, which must not change state.
            Task { ended() }
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start = CGPoint.zero
        private weak var touch: UITouch?

        func gestureRecognizer(_: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            self.touch = touch
            return true
        }

        func gestureRecognizerShouldBegin(_: UIGestureRecognizer) -> Bool {
            !(touch?.gestureRecognizers ?? []).contains { ($0 as? LevelPan.Recognizer)?.sliding == true }
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { !(other is LevelPan.Recognizer) }
    }
}
