import Foundation
import Observation
import SwiftUI

enum Backend {
    case server(APIClient)
    case demo(DemoHome)
}

/// The home, kept current by the server's event stream. Commands show at once and outrank pushed snapshots that still
/// show the device as it was, the way `use-home.ts` does, so a toggle never flickers back.
@MainActor
@Observable
final class HomeStore {
    private struct Sent {
        var command: DeviceCommand
        var at: Date
        var agreedAt: Date?
    }

    private static let settle: TimeInterval = 8
    private static let agreed: TimeInterval = 2.5
    private static let stale: TimeInterval = 20
    private static let fallbackPoll: TimeInterval = 15
    /// How long a line for a change sent from here waits for the server's; a muted or unlogged device never gets one.
    private static let sentLineLife: TimeInterval = 30

    let backend: Backend
    private(set) var snapshot: HomeSnapshot? {
        didSet {
            revision += 1
            if !loaded, snapshot != nil { loaded = true }
        }
    }
    /// Bumped with every new snapshot, for work derived from it that is cached between them.
    @ObservationIgnored private(set) var revision = 0
    /// Whether a home has been shown yet, for views that wait for it without redrawing at every change.
    private(set) var loaded = false
    private(set) var live = false
    private(set) var loadError: String?
    /// Bumped whenever something changes at home, so readers such as the Activity tile reload.
    private(set) var changes = 0
    /// Bumped whenever the server writes to Activity, so Activity reloads at once rather than at the next change.
    private(set) var activityChanges = 0
    /// Lines for changes sent from here, shown in Activity at once until the server's own lines for them arrive.
    private(set) var sentLines: [ActivityEntry] = []
    /// The latest page of everything in Activity, kept here and on disk so Activity and its tile open on it at once.
    private(set) var recentActivity: [ActivityEntry]?
    var onUnauthorized: (() -> Void)?
    @ObservationIgnored var homeKit: (any HomeKitDeviceSource)? {
        didSet { homeKitChanged() }
    }

    @ObservationIgnored private var recent: [String: Sent] = [:]
    @ObservationIgnored private var levels: [String: Double] = [:]
    @ObservationIgnored private var inFlight = 0
    @ObservationIgnored private var held: HomeSnapshot?
    @ObservationIgnored private var reported: HomeSnapshot?
    private var reportedLive = false
    @ObservationIgnored private var stream: Task<Void, Never>?
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var heardAt = Date.distantPast
    @ObservationIgnored private var messageAt = Date.distantPast
    @ObservationIgnored private var refreshedAt = Date.distantPast
    @ObservationIgnored private var activityLoad: (version: String, read: Int, task: Task<ActivityPage, any Error>)?
    @ObservationIgnored private var activityReads = 0
    /// Paces what the stream and Apple Home report, which arrives in bursts at launch, to one redraw per 100ms.
    @ObservationIgnored private var throttle = UpdateThrottle(interval: 0.1)
    @ObservationIgnored private var queued: (snapshot: HomeSnapshot, live: Bool)?
    #if DEBUG
    @ObservationIgnored private var reportsDelayed = false
    #endif

    @ObservationIgnored private var localHome = LocalAppleHome()
    @ObservationIgnored private var localFile: URL?

    init(backend: Backend, accountScope: String? = nil) {
        self.backend = backend
        if case .demo(let demo) = backend { snapshot = demo.snapshot; reportedLive = true; live = true }
        else if case .server(let client) = backend {
            if let accountScope {
                let file = LocalAppleHome.file(scope: accountScope)
                localFile = file
                if let data = try? Data(contentsOf: file), let local = try? JSONDecoder().decode(LocalAppleHome.self, from: data) {
                    localHome = local
                }
            }
            snapshot = Self.cached(for: client.server)
            recentActivity = Self.cachedActivity()
        }
        reported = snapshot
        if let snapshot, !reportedLive { self.snapshot = Self.unreported(localHome.applying(to: snapshot)) }
        loaded = snapshot != nil
        #if DEBUG
        if case .demo(let demo) = backend, case let count = UserDefaults.standard.integer(forKey: "burst"), count > 0 {
            Task { await simulateBurst(count, demo: demo) }
        }
        if case .demo = backend, case let delay = UserDefaults.standard.double(forKey: "slowHome"), delay > 0 { delayReports(delay) }
        #endif
    }

    /// Whether the home on screen is as it now is: the server has answered since launch, and every device shown has reported,
    /// Apple Home's included, so nothing shown is left over from before.
    var ready: Bool {
        guard hasCurrentLayout, let snapshot else { return false }
        return !snapshot.devices.contains(where: \.unknown)
    }

    /// An incomplete cache can omit entire rooms. Keep it out of the visible
    /// dashboard even if the splash times out while the first request is in flight.
    var hasServerReport: Bool { reportedLive }

    var hasCurrentLayout: Bool {
        guard reportedLive, let snapshot, homeKit?.settling != true else { return false }
        // Discovery can finish just before the throttled merge. Wait for
        // the discovered tiles to be in the snapshot we will actually draw.
        guard let homeKit else { return true }
        return snapshot.devices.filter(\.isHomeKit).map(\.id) == homeKit.devices.map(\.id)
    }

    /// The home as it was last seen, its devices unknown until they report.
    private static func unreported(_ snapshot: HomeSnapshot) -> HomeSnapshot {
        var snapshot = snapshot
        snapshot.devices = snapshot.devices.map { $0.unknown(true) }
        return snapshot
    }

    #if DEBUG
    /// `-slowHome <seconds>` in the demo home: it opens as a home cached at launch would, every device unknown, and reports
    /// that long after, for checking the splash's wait and how tiles show a device not heard from yet.
    func delayReports(_ seconds: Double) {
        guard case .demo(let demo) = backend else { return }
        snapshot = Self.unreported(demo.snapshot)
        reportedLive = false
        reportsDelayed = true
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            reportsDelayed = false
            receive(demo.snapshot)
        }
    }

    /// `-burst <count>` in the demo home: that many device reports over three seconds, a second after launch, the way a
    /// real home's stream and Apple Home reads arrive, for measuring the dashboard under them.
    private func simulateBurst(_ count: Int, demo: DemoHome) async {
        try? await Task.sleep(for: .seconds(1))
        let lights = demo.snapshot.devices.filter { $0.kind == "light" }.map(\.id)
        guard !lights.isEmpty else { return }
        for index in 0..<count {
            demo.send(lights[index % lights.count], .brightness(Double(20 + index % 60)))
            receiveSoon(demo.snapshot)
            try? await Task.sleep(for: .seconds(3 / Double(count)))
        }
    }
    #endif

    /// Whether the stream spoke lately, so the home shown is as it is now, not cached at launch or left from before a suspension.
    var isCurrent: Bool { isDemo || (stream != nil && Date().timeIntervalSince(messageAt) < Self.stale) }

    var isDemo: Bool { if case .demo = backend { true } else { false } }

    // MARK: Live updates

    func start() {
        guard case .server(let client) = backend else { return }
        if stream == nil { stream = Task { await run(client) } }
        if watchdog == nil {
            watchdog = Task { [weak self] in
                if self?.hasServerReport == false { await self?.refresh() }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    await self?.check()
                }
            }
        }
    }

    func stop() {
        stream?.cancel()
        watchdog?.cancel()
        stream = nil
        watchdog = nil
        if case .server(let client) = backend, reportedLive, let reported { Self.cache(reported, for: client.server) }
    }

    /// Waking loads the home at once beside reopening the stream, without waiting out a reconnect delay, unless the stream
    /// is live and was heard from lately.
    func wake() async {
        if !live || Date().timeIntervalSince(heardAt) > Self.stale {
            stream?.cancel()
            stream = nil
        }
        start()
        await refresh()
    }

    private func check() async {
        if Date().timeIntervalSince(heardAt) > Self.stale, live || stream == nil { restartStream() }
        if !live, Date().timeIntervalSince(refreshedAt) > Self.fallbackPoll { await refresh() }
    }

    func networkChanged() async {
        guard case .server = backend, watchdog != nil else { return }
        live = false
        restartStream()
        await refresh()
    }

    private func restartStream() {
        guard case .server(let client) = backend else { return }
        stream?.cancel()
        stream = Task { await run(client) }
    }

    private func run(_ client: APIClient) async {
        var attempt = 0
        while !Task.isCancelled {
            do {
                heardAt = Date()
                for try await message in client.homeStream() {
                    heardAt = Date()
                    messageAt = heardAt
                    attempt = 0
                    live = true
                    switch message {
                    case .snapshot(let snapshot): receiveSoon(snapshot)
                    case .activity: activityChanges += 1
                    case .ping: break
                    }
                }
            } catch let error as APIError where error.unauthorized {
                onUnauthorized?()
                return
            } catch {}
            guard !Task.isCancelled else { return }
            live = false
            attempt += 1
            let delay = min(30, pow(2, Double(attempt - 1))) * Double.random(in: 0.8...1.2)
            try? await Task.sleep(for: .seconds(delay))
        }
    }

    /// `fresh`, for a pull to refresh, has the server read doors and locks from the devices first.
    func refresh(fresh: Bool = false) async {
        switch backend {
        case .demo(let demo):
            #if DEBUG
            if reportsDelayed { return }
            #endif
            receive(demo.snapshot)
        case .server(let client):
            refreshedAt = Date()
            do {
                let home = try await client.home(fresh: fresh)
                queued = nil
                receive(home)
                loadError = nil
            } catch let error as APIError where error.unauthorized {
                onUnauthorized?()
            } catch {
                if !reportedLive { loadError = error.localizedDescription }
            }
        }
    }

    /// Shows Apple Home's devices as they now are, beside the server's last report, paced with the stream's reports.
    func homeKitChanged() {
        if let queued { receiveSoon(queued.snapshot, live: queued.live) } else if let reported { receiveSoon(reported, live: reportedLive) }
    }

    /// A report from the stream or Apple Home: the first after a quiet spell shows at once, and the rest of a burst show
    /// as one. Commands sent from here never wait on this; they show through `show` and `receive`.
    private func receiveSoon(_ next: HomeSnapshot, live: Bool = true) {
        queued = (next, live)
        switch throttle.request(at: Date()) {
        case .now:
            applyQueued()
        case .after(let wait):
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                self?.throttle.fired(at: Date())
                self?.applyQueued()
            }
        case .waiting:
            break
        }
    }

    private func applyQueued() {
        guard let queued else { return }
        self.queued = nil
        receive(queued.snapshot, live: queued.live)
    }

    /// `live` is false while `reported` is still the home cached at launch, which Apple Home links never save over.
    private func receive(_ next: HomeSnapshot, live: Bool = true) {
        let firstReport = live && !reportedLive
        reported = next
        if live { loadError = nil }
        reportedLive = live
        var merged = localHome.applying(to: next)
        merged.devices = next.devices.filter { !$0.isHomeKit }.map { $0.unknown(!live) } + (homeKit?.devices ?? [])
        if let homeKit {
            merged = placed(homeKit.localized(merged))
        }
        if inFlight > 0 { held = next; return }
        let reconciled = reconcile(merged)
        if reconciled != snapshot {
            var transaction = Transaction()
            transaction.disablesAnimations = firstReport
            withTransaction(transaction) { snapshot = reconciled }
            changes += 1
        }
    }

    // MARK: Commands

    func send(_ device: Device, _ command: DeviceCommand, pin: String? = nil) async throws {
        remember([device])
        if pin == nil { show(device, command) }
        let line = noteSent(device, command)
        inFlight += 1
        defer { settled() }
        do {
            switch backend {
            case _ where device.isHomeKit:
                try await sendToHomeKit(device, command)
            case .demo(let demo):
                try? await Task.sleep(for: .milliseconds(180))
                let logged = demo.activity.first?.id
                demo.send(device.id, command)
                held = reconcile(demo.snapshot)
                if demo.activity.first?.id != logged { activityChanges += 1 }
            case .server(let client):
                try await client.send(device.id, command, pin: pin)
            }
            if pin != nil { show(device, command) }
        } catch {
            if recent[device.id]?.command == command {
                recent[device.id] = nil
                replace(device)
            }
            sentLines.removeAll { $0.id == line?.id }
            throw error
        }
    }

    /// A line for switching a light, switch or fan on or off from here, which happens at once, so Activity need not wait
    /// for the server to notice it.
    private func noteSent(_ device: Device, _ command: DeviceCommand) -> ActivityEntry? {
        if device.isHomeKit, muted.contains(where: { $0.id == device.id }) { return nil }
        guard case .power(let on) = command, ["light", "switch", "fan"].contains(device.kind), device.base.quiet != true else { return nil }
        let now = Date()
        let line = ActivityEntry(id: "sent:\(UUID().uuidString)", at: ISO8601.string(now), deviceId: device.id, name: device.name, room: device.room,
                                 what: on ? "turned on" : "turned off", category: "lights", tone: "info", source: device.isHomeKit ? "apple-home" : "hearth")
        // An earlier line for the same device stays, so on then off reads as both until the server tells of them.
        sentLines = sentLines.filter { now.timeIntervalSince($0.date) < Self.sentLineLife } + [line]
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.sentLineLife))
            self?.sentLines.removeAll { $0.id == line.id }
        }
        return line
    }


    /// Apple Home devices open with the hold even when the household uses the PIN, which only the server checks. A
    /// write returns once the accessory has been read back, so its real state replaces the one shown at once.
    private func sendToHomeKit(_ device: Device, _ command: DeviceCommand) async throws {
        guard let homeKit else { throw APIError(status: 503, message: "Turn on Apple Home devices in Settings, Cameras.") }
        try await homeKit.send(device, command)
        recent[device.id] = nil
        if let reported { receive(queued?.snapshot ?? reported, live: queued?.live ?? reportedLive) }
        queued = nil
    }

    /// The server sets everything but the Apple Home devices, which it cannot reach, so this device sets those itself.
    func run(_ scene: HearthScene) async throws -> SceneRun {
        if Device.isHomeKit(scene.id) {
            var result = SceneRun(ran: 0, failed: [])
            for action in scene.actions {
                let local = Device.isHomeKit(action.deviceId)
                let id = local ? homeKit?.resolve(action.deviceId, label: nil) : action.deviceId
                guard let id, let device = snapshot?.device(id), device.isHomeKit == local,
                      let command = action.command, !device.isSensitive(command) else {
                    result.failed.append(.init(name: "Device", error: "Unavailable or requires confirmation."))
                    continue
                }
                do { try await send(device, command); result.ran += 1 }
                catch { result.failed.append(.init(name: device.name, error: error.localizedDescription)) }
            }
            return result
        }
        inFlight += 1
        defer { settled() }
        let local = homeKitSteps(scene)
        for action in scene.actions {
            if let command = action.command, let device = snapshot?.device(action.deviceId) { show(device, command) }
        }
        for (device, commands) in local { for command in commands { show(device, command) } }
        let served: SceneRun
        switch backend {
        case .demo(let demo):
            try? await Task.sleep(for: .milliseconds(250))
            served = demo.runScene(scene.id)
            held = demo.snapshot
        case .server(let client):
            do {
                served = try await client.runScene(scene.id)
            } catch {
                for action in scene.actions where recent[action.deviceId]?.command == action.command { recent[action.deviceId] = nil }
                await refresh()
                throw error
            }
        }
        guard !local.isEmpty else { return served }
        let failed = await withTaskGroup(of: SceneRun.Failure?.self) { group in
            for (device, commands) in local {
                group.addTask {
                    do {
                        for command in commands { try await self.sendToHomeKit(device, command) }
                        return nil
                    } catch {
                        return SceneRun.Failure(name: device.name, error: error.localizedDescription)
                    }
                }
            }
            var failed: [SceneRun.Failure] = []
            for await failure in group { if let failure { failed.append(failure) } }
            return failed
        }
        return SceneRun(ran: served.ran + local.count - failed.count, failed: served.failed + failed)
    }

    /// A scene's Apple Home steps this device can match, by device; ones it cannot, and any that would open the home, are left out.
    private func homeKitSteps(_ scene: HearthScene) -> [(Device, [DeviceCommand])] {
        guard let homeKit else { return [] }
        var steps: [(Device, [DeviceCommand])] = []
        for action in scene.actions where Device.isHomeKit(action.deviceId) {
            guard let command = action.command, let id = homeKit.resolve(action.deviceId, label: nil), let device = snapshot?.device(id), !device.isSensitive(command) else { continue }
            if let index = steps.firstIndex(where: { $0.0.id == id }) { steps[index].1.append(command) } else { steps.append((device, [command])) }
        }
        return steps
    }

    private func show(_ device: Device, _ command: DeviceCommand) {
        recent[device.id] = Sent(command: command, at: Date())
        replace(predict(snapshot?.device(device.id) ?? device, command))
    }

    private func replace(_ device: Device) {
        guard var current = snapshot, let index = current.devices.firstIndex(where: { $0.id == device.id }) else { return }
        current.devices[index] = device
        snapshot = current
    }

    private func settled() {
        inFlight -= 1
        if inFlight == 0, let held {
            self.held = nil
            receive(held, live: reportedLive)
        }
    }

    // MARK: Reconciling

    private func remember(_ devices: [Device]) {
        for case .light(let light) in devices where light.on && light.brightness > 0 { levels[light.id] = light.brightness }
    }

    /// A light switched on comes back at its last brightness rather than the 0 it reports while off.
    private func predict(_ device: Device, _ command: DeviceCommand) -> Device {
        let next = device.applying(command)
        if case .light(var light) = next, light.dimmable, light.on, light.brightness == 0 {
            light.brightness = levels[light.id] ?? 100
            return .light(light)
        }
        return next
    }

    private func agrees(_ device: Device, _ command: DeviceCommand) -> Bool {
        if case .light(let light) = device, case .brightness(let value) = command { return light.on && abs(light.brightness - value) <= 1 }
        if case .cover(let cover) = device, case .cover(let action) = command, cover.state == ["open": "open", "close": "closed"][action] { return true }
        if case .thermostat(let reported) = device, case .thermostatFanTimer = command, case .thermostat(let predicted) = device.applying(command) {
            return reported.fanMode == predicted.fanMode && (reported.fanUntil == nil) == (predicted.fanUntil == nil)
        }
        return device.applying(command) == device
    }

    /// A light switching on can report itself on before its brightness, which would drop its level to 0 in between.
    private func reconcile(_ next: HomeSnapshot) -> HomeSnapshot {
        remember(next.devices)
        let now = Date()
        var result = next
        for (index, reported) in next.devices.enumerated() {
            var device = reported
            if case .light(let light) = reported, light.on {
                device = predict(reported, .power(true))
                result.devices[index] = device
            }
            guard var sent = recent[device.id] else { continue }
            let outranks: Bool
            if now.timeIntervalSince(sent.at) > Self.settle {
                outranks = false
            } else if agrees(device, sent.command) {
                sent.agreedAt = sent.agreedAt ?? now
                outranks = false
            } else {
                outranks = sent.agreedAt.map { now.timeIntervalSince($0) < Self.agreed } ?? true
            }
            if outranks {
                result.devices[index] = predict(device, sent.command)
            } else if now.timeIntervalSince(sent.at) > Self.settle || sent.agreedAt.map({ now.timeIntervalSince($0) >= Self.agreed }) == true {
                recent[device.id] = nil
                continue
            }
            recent[device.id] = sent
        }
        return result
    }

    // MARK: Widgets

    /// Runs a server action by name, or its demo twin, then shows the home as it now is.
    @discardableResult
    func perform(_ name: String, _ args: JSONValue...) async throws -> String? {
        switch backend {
        case .demo(let demo):
            try? await Task.sleep(for: .milliseconds(150))
            let id = try demo.perform(name, args)
            receive(demo.snapshot)
            changes += 1
            return id
        case .server(let client):
            let id = try await client.perform(name, args)
            await refresh()
            changes += 1
            return id
        }
    }

    /// Reads a server endpoint, or what the demo home has for it.
    func fetch<T: Decodable & Sendable>(_ path: String, demo: @MainActor (DemoHome) throws -> T) async throws -> T {
        switch backend {
        case .demo(let home):
            try? await Task.sleep(for: .milliseconds(120))
            return try demo(home)
        case .server(let client):
            return try await client.get(path)
        }
    }

    // MARK: Editing

    /// Saves a page's tiles, showing them at once; the server's next snapshot confirms them, and a refusal reloads.
    func saveLayout(pageId: String, tiles: [Tile]) async throws {
        try await saveLayout(pageId: pageId, saved: tiles.map(\.saved))
    }

    func saveLayout(pageId: String, saved: [SavedTile]) async throws {
        if var current = snapshot, let index = current.pages.firstIndex(where: { $0.id == pageId }) {
            current.pages[index].layout = saved
            snapshot = placed(current)
        }
        switch backend {
        case .demo(let demo):
            demo.saveLayout(pageId: pageId, tiles: saved)
        case .server(let client):
            do {
                var pending = localHome
                let share = pending.pendingLayout(saved, page: pageId)
                let previous = reported?.pages.first { $0.id == pageId }?.layout ?? []
                let tiles = try SharedAppleLink.layout(share, stored: previous, source: homeKit)
                try await client.saveLayout(pageId: pageId, tiles: tiles)
                // Preserve unrelated drafts edited while the server was responding.
                var next = localHome
                next.pages[pageId] = pending.pages[pageId]
                if next != localHome { try persist(next) }
            } catch {
                await refresh()
                throw error
            }
        }
    }

    private func persist(_ local: LocalAppleHome) throws {
        guard let localFile else { throw APIError(status: 0, message: "Sign in to save changes on this device.") }
        try local.write(to: localFile)
        localHome = local
    }

    func deleteLocalAppleHome() {
        if let localFile { try? FileManager.default.removeItem(at: localFile) }
        localHome = LocalAppleHome()
    }

    /// Shared scenes keep the same ID on edit. Saving a legacy local draft
    /// once creates its shared counterpart and retargets existing tiles.
    func saveScene(_ input: SceneInput, existing: String?) async throws -> String? {
        var input = input
        for action in input.actions where Device.isHomeKit(action.deviceId) {
            let local = homeKit?.resolve(action.deviceId, label: nil) ?? action.deviceId
            guard let command = action.command, command != .lock(false),
                  snapshot?.device(local)?.isSensitive(command) != true else {
                throw APIError(status: 400, message: "Scenes can’t unlock or open an entry.")
            }
        }
        if !isDemo {
            for i in input.actions.indices {
                let id = input.actions[i].deviceId
                guard Device.isHomeKit(id) else { continue }
                let link = homeKit?.link(id) ?? id
                input.actions[i].deviceId = try SharedAppleLink.portable(link)
            }
        }
        if let existing, !Device.isHomeKit(existing) {
            try await perform("updateScene", .string(existing), JSONValue(input))
            return existing
        }
        let created = try await perform("createScene", JSONValue(input))
        if let existing, let created {
            var next = localHome
            next.scenes.removeAll { $0.id == existing }
            var changed: [String] = []
            for page in Array(next.pages.keys) {
                guard var slots = next.pages[page] else { continue }
                for index in slots.indices where slots[index].tile.link == "scene:" + existing {
                    slots[index].tile.link = "scene:" + created
                    changed.append(page)
                }
                next.pages[page] = slots
            }
            try persist(next)
            if let reported { receive(reported, live: reportedLive) }
            for id in Set(changed) {
                if let page = snapshot?.pages.first(where: { $0.id == id }) {
                    // If the page save fails, the new link stays in the local
                    // overlay and the next page edit can publish it safely.
                    do { try await saveLayout(pageId: id, saved: page.layout) }
                    catch { loadError = "Scene saved. Edit the dashboard to retry sharing its tile." }
                }
            }
        }
        return created
    }

    func removeDeviceScene(_ id: String) throws {
        var updated = localHome
        updated.scenes.removeAll { $0.id == id }
        for page in updated.pages.keys { updated.pages[page]?.removeAll { $0.tile.link == "scene:" + id } }
        try persist(updated)
        if let reported { receive(reported, live: reportedLive) }
    }

    /// Apple Home devices in the Hearth room a tile gives them, else in their Apple Home room, which Hearth never changes.
    private func placed(_ snapshot: HomeSnapshot) -> HomeSnapshot {
        guard let homeKit else { return snapshot }
        var rooms: [String: String] = [:]
        for tile in snapshot.pages.flatMap(\.layout) {
            if let link = tile.link, let room = tile.options?.text("room"), rooms[link] == nil { rooms[link] = room }
        }
        let own = Dictionary(homeKit.devices.map { ($0.id, $0.room) }, uniquingKeysWith: { first, _ in first })
        var snapshot = snapshot
        snapshot.devices = snapshot.devices.map { device in
            guard device.isHomeKit else { return device }
            let room = rooms[device.id] ?? own[device.id].flatMap(\.self)
            return device.room == room ? device : device.inRoom(room)
        }
        return snapshot
    }

    func templates() async throws -> [LayoutTemplate] {
        switch backend {
        case .demo(let demo): demo.templates
        case .server(let client): try await client.templates()
        }
    }

    enum RoomChange {
        case add(String), rename(String, String), remove(String), order([String])
    }

    func change(_ room: RoomChange) async throws {
        guard var current = snapshot else { return }
        switch room {
        case .add(let name): if !current.rooms.contains(name) { current.rooms.append(name) }
        case .rename(let from, let to): current.rooms = current.rooms.map { $0 == from ? to : $0 }; current.devices = current.devices.map { $0.room == from ? $0.inRoom(to) : $0 }
        case .remove(let name): current.rooms.removeAll { $0 == name }; current.devices = current.devices.map { $0.room == name ? $0.inRoom(nil) : $0 }
        case .order(let order): current.rooms = order
        }
        snapshot = current
        changes += 1
        switch backend {
        case .demo(let demo):
            if case .rename(let from, let to) = room { demo.moveRoom(from, to: to) }
            if case .remove(let name) = room { demo.moveRoom(name, to: nil) }
            demo.setRooms(current.rooms)
        case .server(let client):
            do {
                switch room {
                case .add(let name): try await client.rooms("POST", ["name": .string(name)])
                case .rename(let from, let to): try await client.rooms("PATCH", ["from": .string(from), "to": .string(to)])
                case .remove(let name): try await client.rooms("DELETE", ["name": .string(name)])
                case .order(let order): try await client.rooms("PUT", ["order": .array(order.map(JSONValue.string))])
                }
            } catch {
                await refresh()
                throw error
            }
        }
    }

    enum PageChange {
        case add(String), rename(String, String), move(String, Int), remove(String)
    }

    /// Adds, renames, moves, or deletes a dashboard page, showing it at once; returns a new page's id.
    @discardableResult
    func change(_ page: PageChange) async throws -> String? {
        guard var pages = snapshot?.pages else { return nil }
        var made: String?
        switch page {
        case .add(let name):
            guard pages.count < 12 else { throw APIError(status: 400, message: "You can have up to 12 pages.") }
            made = "page-\(UUID().uuidString.lowercased())"
            pages.append(DashboardPage(id: made ?? "", name: name, layout: []))
        case .rename(let id, let name): pages = pages.map { $0.id == id ? DashboardPage(id: id, name: name, layout: $0.layout) : $0 }
        case .move(let id, let by):
            guard let from = pages.firstIndex(where: { $0.id == id }), pages.indices.contains(from + by) else { return nil }
            pages.swapAt(from, from + by)
        case .remove(let id):
            guard pages.count > 1 else { throw APIError(status: 400, message: "Keep at least one page.") }
            pages.removeAll { $0.id == id }
        }
        snapshot?.pages = pages
        changes += 1
        switch backend {
        case .demo(let demo):
            demo.setPages(pages)
            return made
        case .server(let client):
            do {
                switch page {
                case .add(let name): made = try await client.change("pages", "POST", ["name": .string(name)]).id
                case .rename(let id, let name): try await client.change("pages", "PATCH", ["id": .string(id), "name": .string(name)])
                case .move(let id, let by): try await client.change("pages", "PUT", ["id": .string(id), "by": .number(Double(by))])
                case .remove(let id): try await client.change("pages", "DELETE", ["id": .string(id)])
                }
                await refresh()
                return made
            } catch {
                await refresh()
                throw error
            }
        }
    }

    /// Devices kept out of Activity.
    var muted: [Device] {
        let devices = snapshot?.devices ?? []
        if case .demo(let demo) = backend { return devices.filter { demo.quiet.contains($0.id) } }
        let quietTiles = Set(snapshot?.pages.flatMap(\.layout).filter { $0.options?.flag("quiet") == true }.compactMap(\.link) ?? [])
        let quietKeys = Set(snapshot?.appleQuiet ?? [])
        return devices.filter { device in
            guard device.isHomeKit else { return device.base.quiet == true }
            return quietTiles.contains(device.id) || homeKit?.activityKey(device.id).map(quietKeys.contains) == true
        }
    }

    /// A shared Apple Home tile can suppress its local activity on each device.
    func setQuiet(_ deviceIds: [String], _ quiet: Bool) async throws {
        let tiled = Set((snapshot?.pages.flatMap(\.layout) ?? []).compactMap(\.link))
        let apple = Set(deviceIds.filter(Device.isHomeKit))
        let others = deviceIds.filter { !Device.isHomeKit($0) }
        if !apple.isEmpty { try await quietTiles(apple.intersection(tiled), quiet) }
        switch backend {
        case .demo(let demo): demo.setQuiet(others, quiet)
        case .server(let client):
            guard !others.isEmpty else { break }
            for id in others { try await client.change("devices", "PATCH", ["id": .string(id), "change": .object(["quiet": .bool(quiet)])]) }
            await refresh()
        }
        changes += 1
        activityChanges += 1
    }

    private func quietTiles(_ links: Set<String>, _ quiet: Bool) async throws {
        for page in snapshot?.pages ?? [] where page.layout.contains(where: { $0.link.map(links.contains) == true }) {
            try await saveLayout(pageId: page.id, saved: page.layout.map { tile in
                guard let link = tile.link, links.contains(link) else { return tile }
                var tile = tile, options = tile.options ?? [:]
                options["quiet"] = quiet ? .bool(true) : nil
                tile.options = options.isEmpty ? nil : options
                return tile
            })
        }
    }

    /// Renames a device everywhere in Hearth, Activity included, or gives it back the integration's name when `name` is nil.
    func rename(_ deviceId: String, to name: String?) async throws {
        if let device = snapshot?.device(deviceId) { replace(device.named(name)) }
        switch backend {
        case .demo(let demo): demo.rename(deviceId, to: name)
        case .server(let client):
            do { try await client.change("devices", "PATCH", ["id": .string(deviceId), "change": .object(["name": name.map(JSONValue.string) ?? .null])]) } catch {
                await refresh()
                throw error
            }
            await refresh()
        }
        changes += 1
    }

    /// Moves a device to a room in Hearth only, adding the room to the home's list; the integration keeps its own area.
    func move(_ deviceId: String, to room: String) async throws {
        if var current = snapshot, let index = current.devices.firstIndex(where: { $0.id == deviceId }) {
            current.devices[index] = current.devices[index].inRoom(room.isEmpty ? nil : room)
            if !room.isEmpty, !current.rooms.contains(room) { current.rooms.append(room) }
            snapshot = current
        }
        switch backend {
        case .demo(let demo): demo.move(deviceId, to: room)
        case .server(let client):
            do { try await client.change("devices", "PATCH", ["id": .string(deviceId), "change": .object(["room": .string(room)])]) } catch {
                await refresh()
                throw error
            }
            await refresh()
        }
        changes += 1
    }

    /// Shows an on/off device as a light, switch or fan in Hearth; nil shows it as its integration reports it.
    func showAs(_ deviceId: String, _ kind: String?) async throws {
        switch backend {
        case .demo(let demo):
            demo.showAs(deviceId, kind)
            receive(demo.snapshot)
        case .server(let client):
            try await client.change("devices", "PATCH", ["id": .string(deviceId), "change": .object(["kind": kind.map(JSONValue.string) ?? .null])])
            await refresh()
        }
        changes += 1
    }

    // MARK: Assistant

    /// Never forward a locally generated answer or accessory context to a remote assistant.
    var deviceOnlyAssistant: Bool {
        if case .demo = backend { return false }
        return UserDefaults.standard.bool(forKey: "homeKitDevices") || UserDefaults.standard.bool(forKey: "homeKitCameras") ||
            snapshot?.devices.contains(where: \.isHomeKit) == true ||
            snapshot?.pages.contains { $0.layout.contains(where: LocalAppleHome.isPrivate) } == true ||
            snapshot?.scenes.contains { $0.actions.contains { Device.isHomeKit($0.deviceId) } } == true
    }

    func assistantStatus() async throws -> AssistantStatus {
        switch backend {
        case .demo: AssistantStatus(configured: true, label: "Demo")
        case .server(let client): try await client.assistant()
        }
    }

    func ask(_ messages: [AssistantTurn]) async throws -> AssistantReply {
        switch backend {
        case .demo: return await DemoAssistant.reply(to: messages.last?.text ?? "", in: self)
        case .server(let client):
            guard !deviceOnlyAssistant else { throw APIError(status: 0, message: "Apple Home questions stay on this device.") }
            let reply = try await client.ask(messages)
            await refresh()
            return reply
        }
    }

    // MARK: Activity and automations

    func activity(before: String? = nil, category: String? = nil, room: String? = nil) async throws -> ActivityPage {
        switch backend {
        case .demo(let demo):
            let entries = demo.activity.filter { entry in
                before.map { entry.at < $0 } ?? true && category.map { entry.category == $0 } ?? true && room.map { entry.room == $0 } ?? true && !demo.quiet.contains(entry.deviceId ?? "")
            }
            return ActivityPage(entries: Array(entries.prefix(30)), more: entries.count > 30)
        case .server(let client):
            return try await client.activity(before: before, category: category, room: room)
        }
    }

    /// What Activity may have to read again for: a write the stream told of, or while the stream is down, any change.
    var activityVersion: String { "\(activityChanges)|\(live ? 0 : changes)" }

    /// The latest page of everything, read once however many readers ask for the same `activityVersion`, and kept.
    @discardableResult
    func loadRecentActivity() async throws -> ActivityPage {
        let version = activityVersion
        let task: Task<ActivityPage, any Error>, read: Int
        if let load = activityLoad, load.version == version {
            (task, read) = (load.task, load.read)
        } else {
            activityReads += 1
            (task, read) = (Task { try await self.activity() }, activityReads)
            activityLoad = (version, read, task)
        }
        defer { if activityLoad?.task == task { activityLoad = nil } }
        let page = try await task.value
        // A read started before a newer one may answer after it, with a page that no longer has the latest changes.
        if read == activityReads, page.entries != recentActivity {
            recentActivity = page.entries
            if case .server(let client) = backend { Self.cacheActivity(page.entries, for: client.server) }
        }
        return page
    }

    func automations() async throws -> AutomationList {
        switch backend {
        case .demo(let demo): AutomationList(automations: demo.automations, location: HomeLocation(name: "Toronto", latitude: 43.65, longitude: -79.38), sun: demo.snapshot.sun)
        case .server(let client): try await client.automations()
        }
    }

    // MARK: Cache

    private static var cacheURL: URL { AppGroup.snapshotURL }

    private static let cacheServerKey = "cachedHomeServer"

    /// The last home this server sent; a cache written for another server, or by the demo, is dropped unread.
    private static func cached(for server: URL) -> HomeSnapshot? {
        guard UserDefaults.standard.string(forKey: cacheServerKey) == server.absoluteString else {
            clearCache()
            return nil
        }
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? JSONDecoder().decode(HomeSnapshot.self, from: data)
    }

    private static func cache(_ snapshot: HomeSnapshot, for server: URL) {
        try? JSONEncoder().encode(snapshot.withoutHomeKit).write(to: cacheURL, options: .atomic)
        UserDefaults.standard.set(server.absoluteString, forKey: cacheServerKey)
    }

    private static var activityURL: URL { URL.cachesDirectory.appending(path: "activity.json") }

    /// Activity's latest page, kept under the same server as the home, and cleared with it.
    private static func cachedActivity() -> [ActivityEntry]? {
        (try? Data(contentsOf: activityURL)).flatMap { try? JSONDecoder().decode([ActivityEntry].self, from: $0) }
    }

    private static func cacheActivity(_ entries: [ActivityEntry], for server: URL) {
        try? JSONEncoder().encode(entries).write(to: activityURL, options: .atomic)
        UserDefaults.standard.set(server.absoluteString, forKey: cacheServerKey)
    }

    static func clearCache() {
        try? FileManager.default.removeItem(at: activityURL)
        try? FileManager.default.removeItem(at: cacheURL)
        UserDefaults.standard.removeObject(forKey: cacheServerKey)
    }
}
