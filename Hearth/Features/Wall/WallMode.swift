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
                if settings.enabled {
                    Color.black.opacity(wall.night ? settings.dimLevel : 0).ignoresSafeArea().allowsHitTesting(false)
                }
            }
            .overlay {
                if settings.enabled && wall.resting {
                    RestScreen(settings: settings, night: wall.night)
                        .contentShape(Rectangle())
                        .onTapGesture { wall.wake() }
                        .transition(.opacity)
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
            .animation(.easeInOut(duration: 0.4), value: wall.moments.first?.id)
            .statusBarHidden(settings.enabled && (wall.resting || !wall.moments.isEmpty))
            .persistentSystemOverlays(settings.enabled && wall.resting ? .hidden : .automatic)
            .background { if settings.enabled { TouchWatcher { wall.touched() } } }
            .environment(wall)
            .onAppear { wall.store = store }
            .onChange(of: store.snapshot?.devices, initial: true) { _, devices in wall.observe(devices ?? []) }
            .onChange(of: phase) { _, phase in wall.setPhase(phase) }
    }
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
