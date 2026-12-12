import SwiftUI

/// A finger held still for `duration` that then follows the finger, on UIKit's long press. Until the hold completes it
/// claims nothing, so a swipe that starts on it scrolls the page, which a SwiftUI long press sequenced before a drag
/// blocks from the first touch.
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

        func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool { true }
    }
}
