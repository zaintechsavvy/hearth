import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// A drag that sets a level. One that moves mostly sideways anywhere on the view claims the touch at once. One along
/// `track`, a vertical slider in the view's own space, claims it at once when `grabs` (a drawn slider the finger can aim
/// at), and otherwise only after the finger rests on it for `rest` before moving, with a light tap; sooner, or as a flick,
/// it fails, and the scroll view, which waits for it, scrolls the page. A touch that never moves leaves taps and holds alone.
struct LevelPan: UIGestureRecognizerRepresentable {
    enum Axis { case horizontal, vertical }

    static let flick: CGFloat = 900
    static let rest: TimeInterval = 0.18
    static let slop: CGFloat = 6

    var enabled = true
    var track: CGRect?
    var grabs = false
    var changed: (Axis, CGSize) -> Void
    var ended: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(converter: converter) }

    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let recognizer = Recognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: Recognizer, context: Context) {
        recognizer.isEnabled = enabled
        context.coordinator.track = track
        context.coordinator.grabs = grabs
    }

    func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            changed(context.coordinator.axis, recognizer.travel)
        case .ended:
            ended()
        case .cancelled:
            Task { ended() }
        default:
            break
        }
    }

    /// A pan that notes whether its finger rested before it first moved further than `slop`, and how far it has travelled
    /// from where it landed, which a pan's own translation counts only from where it began.
    final class Recognizer: UIPanGestureRecognizer {
        private var start: (point: CGPoint, time: TimeInterval)?
        private var moved: TimeInterval?
        private(set) var travel = CGSize.zero

        var rested: Bool {
            guard let start else { return false }
            return (moved ?? ProcessInfo.processInfo.systemUptime) - start.time >= LevelPan.rest
        }

        var sliding: Bool { moved != nil && rested && (delegate as? Coordinator)?.onTrack == true }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if start == nil, let touch = touches.first { start = (touch.location(in: nil), touch.timestamp) }
            super.touchesBegan(touches, with: event)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            if let start, let touch = touches.first {
                let point = touch.location(in: nil)
                travel = CGSize(width: point.x - start.point.x, height: point.y - start.point.y)
                if moved == nil, hypot(travel.width, travel.height) > LevelPan.slop { moved = touch.timestamp }
            }
            super.touchesMoved(touches, with: event)
        }

        override func reset() {
            super.reset()
            start = nil
            moved = nil
            travel = .zero
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let converter: CoordinateSpaceConverter
        var track: CGRect?
        var grabs = false
        var axis = Axis.horizontal

        init(converter: CoordinateSpaceConverter) { self.converter = converter }

        var onTrack: Bool {
            let now = converter.location(in: .local), offset = converter.translation(in: .local) ?? .zero
            return track?.contains(CGPoint(x: now.x - offset.x, y: now.y - offset.y)) == true
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? Recognizer else { return false }
            let moved = pan.translation(in: pan.view)
            let speed = pan.velocity(in: pan.view)
            let still = moved == .zero
            let x = still ? speed.x : moved.x, y = still ? speed.y : moved.y
            if abs(x) > abs(y) * 1.2 {
                axis = .horizontal
                return true
            }
            guard onTrack else { return false }
            axis = .vertical
            if grabs { return true }
            guard pan.rested, abs(speed.y) < LevelPan.flick else { return false }
            Haptics.tap()
            return true
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView && other is UIPanGestureRecognizer
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            !(other.view is UIScrollView) && !(other.delegate is HoldThenDrag.Coordinator)
        }
    }
}
