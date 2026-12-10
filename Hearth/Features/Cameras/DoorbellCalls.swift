import SwiftUI
import UIKit

extension EnvironmentValues {
    @Entry var lookAtDoor = EnvironmentAction<Entity<Event>> { _ in }
}

extension View {
    /// Shows a doorbell ring that arrives over the home stream, as `doorbell-call.tsx` does, or from an Apple Home doorbell
    /// while the app is open, and a doorbell tile's look at the door.
    func doorbellCalls() -> some View { modifier(DoorbellCallsModifier()) }
}

private struct DoorbellCallsModifier: ViewModifier {
    @Environment(HomeStore.self) private var store
    @State private var calls = DoorbellCalls()

    func body(content: Content) -> some View {
        content
            .environment(\.lookAtDoor, EnvironmentAction { calls.show(.init(doorbell: $0, looking: true), store) })
            .onChange(of: store.snapshot?.devices, initial: true) { calls.observe(store) }
            .onChange(of: store.isDemo, initial: true) { _, demo in
                HomeKitCameras.shared.demo = demo
                HomeKitCameras.shared.ring = { [calls] camera in calls.ring(camera, store) }
            }
            .task {
                guard store.isDemo, UserDefaults.standard.bool(forKey: "ring") else { return }
                try? await Task.sleep(for: .seconds(1.5))
                await DemoCameras.ring(store)
            }
    }
}

/// Rings, held above everything in a window of their own so an open sheet or full screen camera cannot hide them.
/// Rings from before the app saw the home stay quiet.
@MainActor
@Observable
final class DoorbellCalls {
    struct Call: Equatable {
        var doorbell: Entity<Event>
        var looking: Bool
    }

    private static let fresh: TimeInterval = 60

    private(set) var call: Call?
    @ObservationIgnored private var seen: [String: String?]?
    @ObservationIgnored private var window: UIWindow?

    func observe(_ store: HomeStore) {
        guard let devices = store.snapshot?.devices else { return }
        let doorbells = devices.compactMap { device -> Entity<Event>? in
            if case .event(let event) = device, event.eventClass == "doorbell" { event } else { nil }
        }
        guard var seen else {
            seen = Dictionary(doorbells.map { ($0.id, $0.last) }, uniquingKeysWith: { first, _ in first })
            return
        }
        for doorbell in doorbells {
            let previous = seen.updateValue(doorbell.last, forKey: doorbell.id)
            guard let last = doorbell.last, previous != .some(last), let at = ISO8601.parse(last), Date().timeIntervalSince(at) < Self.fresh else { continue }
            if case .server(let client) = store.backend { Task { try? await client.reportRing(doorbell.id, at: last) } }
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            show(Call(doorbell: doorbell, looking: false), store)
        }
        self.seen = seen
    }

    /// An Apple Home doorbell has no Hearth device, so its ring stands in for one showing its own camera.
    func ring(_ camera: HomeKitCamera, _ store: HomeStore) {
        let base = DeviceBase(id: "\(HomeKitCameras.linkPrefix)doorbell:\(camera.id)", integrationId: "homekit", name: camera.name, room: camera.room, available: true)
        let doorbell = Entity(base: base, state: Event(eventClass: "doorbell", last: ISO8601.string(Date()), camera: HomeKitCameras.linkPrefix + camera.id))
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        show(Call(doorbell: doorbell, looking: false), store)
    }

    func show(_ call: Call, _ store: HomeStore) {
        self.call = call
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState != .background }) else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert
        window.overrideUserInterfaceStyle = .dark
        let host = UIHostingController(rootView: DoorbellCallView(calls: self).environment(store))
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.alpha = 0
        host.view.transform = Self.away
        window.makeKeyAndVisible()
        Self.calmly {
            window.alpha = 1
            host.view.transform = .identity
        }
        self.window = window
    }

    func dismiss() {
        guard let window else { return call = nil }
        self.window = nil
        Self.calmly {
            window.alpha = 0
            window.rootViewController?.view.transform = Self.away
        } completion: {
            window.isHidden = true
            window.windowScene?.windows.first { $0 !== window && !$0.isHidden }?.makeKey()
            if self.window == nil { self.call = nil }
        }
    }

    /// Where the takeover rests before it arrives and after it leaves: a little lower, or in place with Reduce Motion.
    private static var away: CGAffineTransform {
        UIAccessibility.isReduceMotionEnabled ? .identity : CGAffineTransform(translationX: 0, y: 28).scaledBy(x: 0.98, y: 0.98)
    }

    private static func calmly(_ change: @escaping () -> Void, completion: (() -> Void)? = nil) {
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: change) { _ in completion?() }
    }
}

private struct DoorbellCallView: View {
    let calls: DoorbellCalls
    @Environment(HomeStore.self) private var store

    var body: some View {
        if let call = calls.call {
            DoorbellCallContent(call: call, camera: store.snapshot.flatMap { CameraSource(tile: call.doorbell.camera, in: $0) }, backend: store.backend) { calls.dismiss() }
                .id("\(call.doorbell.id) \(call.doorbell.last ?? "") \(call.looking)")
        }
    }
}

/// Someone at the door: the flash, the doorbell's camera live, and Listen when it has sound. An unanswered call closes itself.
private struct DoorbellCallContent: View {
    let call: DoorbellCalls.Call
    let close: () -> Void
    @State private var feed: CameraFeed?
    @State private var flash = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

    private static let unanswered: Duration = .seconds(90)

    init(call: DoorbellCalls.Call, camera: CameraSource?, backend: Backend, close: @escaping () -> Void) {
        self.call = call
        self.close = close
        _feed = State(initialValue: camera.map { CameraFeed(source: $0, backend: backend) })
    }

    var body: some View {
        VStack(spacing: 24) {
            header
            Group {
                if let feed {
                    CameraPicture(feed: feed, fill: false)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .overlay(alignment: .bottomLeading) { CameraChip(feed: feed).padding(12) }
                        .clipShape(.rect(cornerRadius: Tiles.radius, style: .continuous))
                        .task(id: feed.attempt) { await feed.run() }
                } else {
                    ContentUnavailableView("No doorbell camera yet", systemImage: "video.slash",
                                           description: Text("Choose the camera at the door in this doorbell's Customize on the web to see who is there."))
                }
            }
            .frame(maxWidth: 1040, maxHeight: .infinity)
            controls
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color(white: 0.05).opacity(0.82)
                if !call.looking, !reduceMotion {
                    RadialGradient(colors: [Color(hex: "#f6d48a").opacity(0.85), Color(hex: "#e8a54a").opacity(0.3), .clear], center: .top, startRadius: 0, endRadius: 900)
                        .opacity(flash ? 1 : 0)
                        .animation(.easeInOut(duration: 0.35).repeatCount(8, autoreverses: true), value: flash)
                        .onAppear { flash = true }
                }
            }
            .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .task {
            try? await Task.sleep(for: Self.unanswered)
            if !Task.isCancelled, feed?.listening != true { close() }
        }
        .accessibilityAddTraits(.isModal)
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(systemName: "bell.and.waves.left.and.right.fill")
                .font(.system(size: 26))
                .foregroundStyle(Color(hex: "#f6c15b"))
                .symbolEffect(.wiggle, options: .repeat(.continuous), isActive: !call.looking)
                .frame(width: 60, height: 60)
                .background(Circle().fill(Color(hex: "#f6c15b").opacity(0.22)))
            VStack(alignment: .leading, spacing: 2) {
                Text(call.looking ? "At the door" : "Someone is at the door").font((sizeClass == .compact ? Font.title2 : .title).weight(.medium))
                Text([call.doorbell.name, call.doorbell.room].compactMap(\.self).joined(separator: " · ")).font(.subheadline).foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: 1040)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var controls: some View {
        HStack(spacing: 28) {
            if let feed, call.doorbell.hideListen != true, feed.canListen {
                CallButton(label: feed.listening ? "Listening" : "Listen", symbol: feed.listening ? "speaker.wave.2.fill" : "speaker.slash.fill", on: feed.listening) { feed.listening.toggle() }
            }
            CallButton(label: "Dismiss", symbol: "xmark", on: false, action: close)
        }
    }
}

private struct CallButton: View {
    let label: String
    let symbol: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .medium))
                    .frame(width: 72, height: 72)
                    .foregroundStyle(on ? Color.black : Color.white)
                    .background(Circle().fill(on ? Color.white : Color.clear))
                    .glassEffect(.regular.interactive(), in: .circle)
                    .contentTransition(.symbolEffect(.replace))
                Text(label).font(.subheadline.weight(.medium))
            }
        }
        .buttonStyle(.plain)
    }
}
