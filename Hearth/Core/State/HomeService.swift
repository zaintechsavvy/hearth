import Foundation

/// The home as an intent, widget or control reaches it: through the app's live store while the app runs, otherwise
/// straight to the server with the shared token, or to the demo home's last saved snapshot.
@MainActor
enum HomeService {
    static weak var store: HomeStore?

    static func snapshot(cached: Bool = false) async throws -> HomeSnapshot {
        if let snapshot = store?.snapshot { return snapshot }
        switch AppGroup.connection {
        case .server(let url):
            if cached, let snapshot = AppGroup.cachedSnapshot() { return snapshot }
            do {
                let snapshot = try await client(url).home()
                AppGroup.cache(snapshot)
                return snapshot
            } catch let error as APIError where error.unauthorized {
                throw error
            } catch {
                guard let snapshot = AppGroup.cachedSnapshot() else { throw error }
                return snapshot
            }
        case .demo:
            return AppGroup.cachedSnapshot() ?? DemoHome().snapshot
        case .signedOut:
            throw signedOut
        }
    }

    static func send(_ deviceId: String, _ command: DeviceCommand, pin: String? = nil) async throws {
        if let store, let device = store.snapshot?.device(deviceId) {
            try await store.send(device, command, pin: pin)
            return share(store)
        }
        switch AppGroup.connection {
        case .server(let url): try await client(url).send(deviceId, command, pin: pin)
        case .demo: try await demo([PendingCommand(deviceId: deviceId, command: command)])
        case .signedOut: throw signedOut
        }
    }

    @discardableResult
    static func run(_ scene: HearthScene) async throws -> SceneRun {
        if let store {
            let result = try await store.run(scene)
            share(store)
            return result
        }
        switch AppGroup.connection {
        case .server(let url):
            return try await client(url).runScene(scene.id)
        case .demo:
            try await demo(scene.actions.compactMap { action in action.command.map { PendingCommand(deviceId: action.deviceId, command: $0) } })
            return SceneRun(ran: scene.actions.count, failed: [])
        case .signedOut:
            throw signedOut
        }
    }

    /// The latest Activity: the demo home's from the app, or the server's, which the app shares with the extensions.
    static func activity(room: String? = nil) async throws -> [ActivityEntry] {
        let entries: [ActivityEntry]
        if let store, case .demo(let demo) = store.backend {
            entries = demo.activity.filter { !demo.quiet.contains($0.deviceId ?? "") }
        } else {
            switch AppGroup.connection {
            case .server(let url): return try await client(url).activity(before: nil, room: room).entries
            case .demo: entries = AppGroup.cachedActivity()
            case .signedOut: throw signedOut
            }
        }
        return room.map { room in entries.filter { $0.room == room } } ?? entries
    }

    /// Saves the change for the widget or control that asked, which reloads as soon as the intent returns, before the
    /// app's own debounced save, and while the app is in the background.
    private static func share(_ store: HomeStore) {
        if let snapshot = store.snapshot { AppGroup.cache(snapshot) }
    }

    private static var signedOut: APIError { APIError(status: 401, message: "Open Hearth and sign in first.") }

    private static func client(_ url: URL) -> APIClient { APIClient(server: url, token: Keychain.token()) }

    /// Shows the change in the extensions at once and leaves it for the app's demo home, which takes it as it comes to the front.
    private static func demo(_ commands: [PendingCommand]) async throws {
        var snapshot = try await snapshot()
        for command in commands {
            snapshot.apply(command.command, to: command.deviceId)
            AppGroup.queueDemo(command)
        }
        AppGroup.cache(snapshot)
    }
}

private extension HomeSnapshot {
    /// The demo home's covers finish moving at once, as `DemoHome.send` has them.
    mutating func apply(_ command: DeviceCommand, to id: String) {
        guard let index = devices.firstIndex(where: { $0.id == id }) else { return }
        var next = DemoMusic.apply(command, to: devices[index]) ?? devices[index].applying(command)
        if case .cover(var cover) = next, cover.state == "opening" || cover.state == "closing" {
            cover.state = cover.state == "opening" ? "open" : "closed"
            cover.position = cover.state == "open" ? 100 : 0
            next = .cover(cover)
        }
        if next.state.text != devices[index].state.text { next = next.changed(at: Date()) }
        devices[index] = next
    }
}
