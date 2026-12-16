import ActivityKit
import Foundation

/// Starts, updates and ends Live Activities as the stream reports the home changing. Each garage activity's push token
/// goes to the server, which keeps the activity current through APNs while the app is suspended once it has an Apple
/// key. A garage activity the server does not keep is trusted only a few minutes past the app's last look, then shown as
/// last seen, and ends a few minutes after the app leaves the screen, so it never claims a state nobody confirmed.
@MainActor
final class LiveActivityCenter {
    private static let doorbellShown: TimeInterval = 3 * 60
    /// How long a garage state the app saw is trusted. `confirm()` extends it while the stream is live.
    private static let seenFor: TimeInterval = 3 * 60
    /// How long a garage state is trusted when the server pushes changes; `PUSHED_STALE_MS` on the server.
    private static let pushedFor: TimeInterval = 60 * 60
    /// How long a garage activity the server does not keep stays on the Lock Screen after the app leaves.
    private static let shownAfterLeaving: TimeInterval = 4 * 60
    private var previous: HomeSnapshot?
    private var previousTimers: Set<String> = []
    private var started: [String: Date] = [:]
    /// Garage activities the server said it pushes to, by activity id.
    private var pushed: Set<String> = []
    /// Garage doors whose activity ended when the app left, shown again if the door is still open when it returns.
    private var endedOnLeaving: Set<String> = []
    private var tokens: [String: Task<Void, Never>] = [:]

    /// Call only with a home the stream just reported, never one cached from before the app was suspended.
    func update(_ snapshot: HomeSnapshot) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        defer { previous = snapshot }
        for activity in activities(.garage) { follow(activity) }
        for device in snapshot.devices {
            switch device {
            case .cover(let e) where e.coverClass == "garage": garage(device, e.state)
            case .thermostat(let e): countdown(.fanTimer, id: e.id, name: "\(e.name) fan", until: e.fanUntil.flatMap(ISO8601.parse))
            case .event(let e) where e.eventClass == "doorbell": doorbell(e.base, last: e.last)
            default: break
            }
        }
        let timers = (snapshot.widgets ?? []).decoded("timer", as: HouseTimer.self)
        for (item, timer) in timers { countdown(.timer, id: item.id, name: timer.label, until: timer.endsAt.flatMap(ISO8601.parse)) }
        let running = Set(timers.map(\.item.id))
        for activity in activities(.timer) where previousTimers.contains(activity.attributes.sourceId) && !running.contains(activity.attributes.sourceId) { end(activity) }
        previousTimers = running
        for activity in activities(.fanTimer) {
            guard let device = snapshot.device(activity.attributes.sourceId), device.kind != "thermostat" else { continue }
            if !device.isOn || activity.content.state.endsAt.map({ $0 <= Date() }) ?? true { end(activity) }
        }
        for activity in activities(.doorbell) where Date().timeIntervalSince(activity.content.state.since) > Self.doorbellShown { end(activity) }
    }

    /// Shown from the moment a garage door starts moving until it is closed again, with Close on it while open.
    private func garage(_ device: Device, _ state: String) {
        let text = device.state.text
        let moving = state == "opening" || state == "closing"
        let returning = endedOnLeaving.remove(device.id) != nil && state != "closed"
        if let activity = activity(.garage, device.id) {
            guard activity.content.state.state != text else { return }
            let content = HearthActivity.ContentState(state: text, since: Date(), moving: moving)
            if state == "closed" { end(activity, content, after: 10) } else { change(activity, to: content, stale: trusted(activity)) }
        } else if moving, previous?.device(device.id)?.state.text != text {
            start(HearthActivity(kind: .garage, sourceId: device.id, name: device.name), .init(state: text, since: Date(), moving: true), stale: Date().addingTimeInterval(Self.seenFor))
        } else if returning {
            let since = device.base.changedAt.flatMap(ISO8601.parse) ?? Date()
            start(HearthActivity(kind: .garage, sourceId: device.id, name: device.name), .init(state: text, since: since, moving: moving), stale: Date().addingTimeInterval(Self.seenFor))
        }
    }

    private func trusted(_ activity: Activity<HearthActivity>) -> Date {
        Date().addingTimeInterval(pushed.contains(activity.id) ? Self.pushedFor : Self.seenFor)
    }

    /// While the stream is live the app vouches for what each garage activity shows, so it is not marked stale.
    func confirm() {
        for activity in activities(.garage) where !pushed.contains(activity.id) && (activity.content.staleDate?.timeIntervalSinceNow ?? 0) < Self.seenFor / 2 {
            change(activity, to: activity.content.state, stale: trusted(activity))
        }
    }

    /// As the app leaves the screen, each garage activity the server does not keep ends with what it last showed and
    /// leaves the Lock Screen a few minutes later, instead of staying on, claiming a door nobody is watching.
    func leave() {
        for activity in activities(.garage) where !pushed.contains(activity.id) {
            endedOnLeaving.insert(activity.attributes.sourceId)
            end(activity, activity.content.state, after: Self.shownAfterLeaving, stale: activity.content.staleDate)
        }
    }

    /// Sends a garage activity's push token to the server each time iOS issues one.
    private func follow(_ activity: Activity<HearthActivity>) {
        guard tokens[activity.id] == nil, let client = Self.client else { return }
        tokens[activity.id] = Task { [weak self] in
            for await token in activity.pushTokenUpdates {
                let state = activity.content.state
                let registration = LiveActivityRegistration(
                    activityId: activity.id, token: token.map { String(format: "%02x", $0) }.joined(), kind: activity.attributes.kind.rawValue,
                    deviceId: activity.attributes.sourceId, environment: Push.environment,
                    shown: .init(state: state.state, since: ISO8601.string(state.since), endsAt: state.endsAt.map(ISO8601.string), moving: state.moving))
                guard let reply = try? await client.liveActivityToken(registration) else { continue }
                self?.pushes(activity, reply.push)
            }
        }
    }

    private func pushes(_ activity: Activity<HearthActivity>, _ push: Bool) {
        guard push else { pushed.remove(activity.id); return }
        guard pushed.insert(activity.id).inserted else { return }
        change(activity, to: activity.content.state, stale: trusted(activity))
    }

    private static var client: APIClient? {
        guard case .server(let url) = AppGroup.connection else { return nil }
        return APIClient(server: url, token: Keychain.token())
    }

    /// Started when a countdown begins or changes, so one ended from the Lock Screen stays ended.
    private func countdown(_ kind: HearthActivity.Kind, id: String, name: String, until: Date?) {
        let current = activity(kind, id), key = "\(kind.rawValue):\(id)", before = started[key]
        started[key] = until
        guard let until, until > Date() else { if let current { end(current) }; return }
        if let current {
            guard current.content.state.endsAt != until else { return }
            change(current, to: .init(state: "Running", since: Date(), endsAt: until), stale: until)
        } else if until != before {
            start(HearthActivity(kind: kind, sourceId: id, name: name), .init(state: "Running", since: Date(), endsAt: until), stale: until)
        }
    }

    private func doorbell(_ base: DeviceBase, last: String?) {
        guard let last, let rang = ISO8601.parse(last), Date().timeIntervalSince(rang) < 60,
              let before = previous?.device(base.id), case .event(let earlier) = before, earlier.last != last else { return }
        if let current = activity(.doorbell, base.id) { end(current) }
        start(HearthActivity(kind: .doorbell, sourceId: base.id, name: base.name), .init(state: "Rang", since: rang), stale: rang.addingTimeInterval(Self.doorbellShown))
    }

    /// A light, switch or fan on a timer from Ask Hearth, counting down like a thermostat's fan timer until it turns off.
    static func endAll() {
        Task { for activity in Activity<HearthActivity>.activities { await activity.end(nil, dismissalPolicy: .immediate) } }
    }

    static func deviceTimer(_ device: Device, until: Date) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: HearthActivity.ContentState(state: "Running", since: Date(), endsAt: until), staleDate: until)
        if let current = Activity<HearthActivity>.activities.first(where: { $0.attributes.kind == .fanTimer && $0.attributes.sourceId == device.id }) {
            let id = current.id
            Task { await find(id)?.update(content) }
        } else {
            _ = try? Activity.request(attributes: HearthActivity(kind: .fanTimer, sourceId: device.id, name: device.name), content: content, pushType: nil)
        }
    }

    /// A garage activity asks for a push token, and starts without one if iOS cannot issue it.
    func start(_ attributes: HearthActivity, _ state: HearthActivity.ContentState, stale: Date? = nil) {
        let content = ActivityContent(state: state, staleDate: stale)
        guard attributes.kind == .garage else { _ = try? Activity.request(attributes: attributes, content: content, pushType: nil); return }
        guard let activity = (try? Activity.request(attributes: attributes, content: content, pushType: .token)) ?? (try? Activity.request(attributes: attributes, content: content, pushType: nil)) else { return }
        follow(activity)
    }

    private func activities(_ kind: HearthActivity.Kind) -> [Activity<HearthActivity>] {
        Activity<HearthActivity>.activities.filter { $0.attributes.kind == kind && ($0.activityState == .active || $0.activityState == .stale) }
    }

    private func activity(_ kind: HearthActivity.Kind, _ id: String) -> Activity<HearthActivity>? {
        activities(kind).first { $0.attributes.sourceId == id }
    }

    private func change(_ activity: Activity<HearthActivity>, to state: HearthActivity.ContentState, stale: Date? = nil) {
        let id = activity.id, content = ActivityContent(state: state, staleDate: stale)
        Task { await Self.find(id)?.update(content) }
    }

    private func end(_ activity: Activity<HearthActivity>, _ state: HearthActivity.ContentState? = nil, after seconds: TimeInterval = 0, stale: Date? = nil) {
        let id = activity.id, content = state.map { ActivityContent(state: $0, staleDate: stale) }
        let policy: ActivityUIDismissalPolicy = seconds > 0 ? .after(Date().addingTimeInterval(seconds)) : .immediate
        Task { await Self.find(id)?.end(content, dismissalPolicy: policy) }
        tokens.removeValue(forKey: id)?.cancel()
        pushed.remove(id)
        if activity.attributes.kind == .garage, let client = Self.client { Task { try? await client.forgetLiveActivity(id) } }
    }

    private nonisolated static func find(_ id: String) -> Activity<HearthActivity>? {
        Activity<HearthActivity>.activities.first { $0.id == id }
    }

    #if DEBUG
    /// `-activity garage,timer` starts samples of garage, fan, doorbell or timer, for screenshots. The garage opens over a few seconds.
    func sample(_ name: String) {
        let now = Date()
        switch name {
        case "garage":
            start(HearthActivity(kind: .garage, sourceId: "sample:garage", name: "Garage door"), .init(state: "Opening", since: now, moving: true))
            Task {
                try? await Task.sleep(for: .seconds(4))
                if let activity = activity(.garage, "sample:garage") { change(activity, to: .init(state: "Open", since: Date())) }
            }
        case "fan": start(HearthActivity(kind: .fanTimer, sourceId: "sample:thermostat", name: "Living room fan"), .init(state: "Running", since: now, endsAt: now.addingTimeInterval(25 * 60)))
        case "doorbell": start(HearthActivity(kind: .doorbell, sourceId: "sample:doorbell", name: "Front door"), .init(state: "Rang", since: now))
        case "timer": start(HearthActivity(kind: .timer, sourceId: "pasta", name: "Pasta"), .init(state: "Running", since: now, endsAt: now.addingTimeInterval(9 * 60)))
        default: break
        }
    }
    #endif
}
