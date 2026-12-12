import ActivityKit
import Foundation

/// Starts, updates and ends Live Activities as the stream reports the home changing. They are local for now: push
/// updates need an APNs key on the server, which would send to each activity's `pushTokenUpdates`.
@MainActor
final class LiveActivityCenter {
    private static let doorbellShown: TimeInterval = 3 * 60
    private var previous: HomeSnapshot?
    private var previousTimers: Set<String> = []
    private var started: [String: Date] = [:]

    func update(_ snapshot: HomeSnapshot) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        defer { previous = snapshot }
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
        if let activity = activity(.garage, device.id) {
            guard activity.content.state.state != text else { return }
            let content = HearthActivity.ContentState(state: text, since: Date(), moving: moving)
            if state == "closed" { end(activity, content, after: 10) } else { change(activity, to: content) }
        } else if moving, previous?.device(device.id)?.state.text != text {
            start(HearthActivity(kind: .garage, sourceId: device.id, name: device.name), .init(state: text, since: Date(), moving: true))
        }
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

    func start(_ attributes: HearthActivity, _ state: HearthActivity.ContentState, stale: Date? = nil) {
        _ = try? Activity.request(attributes: attributes, content: .init(state: state, staleDate: stale), pushType: nil)
    }

    private func activities(_ kind: HearthActivity.Kind) -> [Activity<HearthActivity>] {
        Activity<HearthActivity>.activities.filter { $0.attributes.kind == kind }
    }

    private func activity(_ kind: HearthActivity.Kind, _ id: String) -> Activity<HearthActivity>? {
        activities(kind).first { $0.attributes.sourceId == id }
    }

    private func change(_ activity: Activity<HearthActivity>, to state: HearthActivity.ContentState, stale: Date? = nil) {
        let id = activity.id, content = ActivityContent(state: state, staleDate: stale)
        Task { await Self.find(id)?.update(content) }
    }

    private func end(_ activity: Activity<HearthActivity>, _ state: HearthActivity.ContentState? = nil, after seconds: TimeInterval = 0) {
        let id = activity.id, content = state.map { ActivityContent(state: $0, staleDate: nil) }
        let policy: ActivityUIDismissalPolicy = seconds > 0 ? .after(Date().addingTimeInterval(seconds)) : .immediate
        Task { await Self.find(id)?.end(content, dismissalPolicy: policy) }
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
