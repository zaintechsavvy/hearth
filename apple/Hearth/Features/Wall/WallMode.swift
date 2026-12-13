import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

extension View {
    /// Wall tablet mode over the app: the night dimming, the resting screen, and full-screen moments.
    func wallMode() -> some View { modifier(WallMode()) }
}

private struct WallMode: ViewModifier {
    @Environment(HomeStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @State private var wall = WallController()

    func body(content: Content) -> some View {
        let settings = wall.settings
        content
            .overlay {
                Color.black.opacity(settings.enabled && wall.night ? settings.dimLevel : 0).ignoresSafeArea().allowsHitTesting(false)
            }
            .overlay {
                Color.black.opacity(settings.enabled && wall.resting ? 1 : 0).ignoresSafeArea().allowsHitTesting(false)
            }
            .overlay {
                if settings.enabled {
                    let shown = wall.resting
                    RestScreen(settings: settings, night: wall.night, shown: shown)
                        .contentShape(Rectangle())
                        .onTapGesture { wall.wake() }
                        .opacity(shown ? 1 : 0)
                        .animation(shown ? WallMotion.clock : WallMotion.clockOut, value: shown)
                        .allowsHitTesting(shown)
                        .accessibilityHidden(!shown)
                }
            }
            .overlay {
                if let moment = wall.moments.first {
                    MomentView(moment: moment, brightness: settings.overlayBrightness(night: wall.night))
                        .id(moment.id)
                        .contentShape(Rectangle())
                        .onTapGesture { wall.dismissMoments() }
                        .transition(.opacity)
                }
            }
            .animation(WallMotion.moment, value: wall.moments.first?.id)
            .statusBarHidden(settings.enabled)
            .persistentSystemOverlays(settings.enabled && wall.resting ? .hidden : .automatic)
            .background { if settings.enabled { TouchWatcher { wall.touched() } } }
            .environment(wall)
            .onAppear { wall.store = store }
            .onChange(of: store.snapshot?.devices, initial: true) { _, devices in wall.observe(devices ?? []) }
            .onChange(of: phase) { _, phase in wall.setPhase(phase) }
    }
}

/// Wall tablet changes fade rather than cut: resting slowly, waking a little quicker so a touch feels answered, and night
/// slowest of all. Each is a crossfade, which Reduce Motion keeps; what moves inside a moment stills itself instead. Resting
/// takes the dashboard to black with `rest` before the clock comes up with `clock`, so the two never show at once; waking
/// lifts the black with `wake` while the clock leaves quicker with `clockOut`.
enum WallMotion {
    /// Seconds until the dashboard is black, and until the clock is fully up after it.
    static let dark = 0.6
    static let settled = dark + 0.7
    static let rest = Animation.easeInOut(duration: dark)
    static let clock = Animation.easeOut(duration: 0.7).delay(dark)
    static let wake = Animation.smooth(duration: 0.5)
    static let clockOut = Animation.smooth(duration: 0.25)
    static let moment = Animation.easeInOut(duration: 0.7)
    static let night = Animation.easeInOut(duration: 2.5)
}

/// Hears every touch in the window without taking it from the control underneath, so the idle delay starts again.
private struct TouchWatcher: UIViewRepresentable {
    let touched: () -> Void

    func makeUIView(context: Context) -> Host { Host(touched: touched) }
    func updateUIView(_ view: Host, context: Context) { view.touched = touched }
    static func dismantleUIView(_ view: Host, coordinator: ()) { view.recognizer.view?.removeGestureRecognizer(view.recognizer) }

    final class Host: UIView {
        var touched: () -> Void
        let recognizer = AnyTouch()

        init(touched: @escaping () -> Void) {
            self.touched = touched
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            recognizer.onTouch = { [weak self] in self?.touched() }
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window, recognizer.view !== window { window.addGestureRecognizer(recognizer) }
        }
    }

    final class AnyTouch: UIGestureRecognizer, UIGestureRecognizerDelegate {
        var onTouch: (() -> Void)?

        override init(target: Any?, action: Selector?) {
            super.init(target: target, action: action)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            delegate = self
        }

        convenience init() { self.init(target: nil, action: nil) }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            onTouch?()
            state = .failed
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
