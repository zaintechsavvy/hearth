import Foundation

/// The home as an intent reaches it: through the app's live store once it runs, otherwise straight to the server with
/// the shared token, or to the demo home's last saved snapshot.
@MainActor
enum HomeService {
    static weak var store: HomeStore?

    static func snapshot(cached: Bool = false) async throws -> HomeSnapshot {
        if let snapshot = store?.snapshot { return snapshot }
        switch AppGroup.connection {
        case .server(let url):
            if cached, let snapshot = AppGroup.cachedSnapshot() { return SentCommands.apply(to: snapshot) }
            do {
                let snapshot = try await client(url).home()
                AppGroup.cache(snapshot)
                return SentCommands.apply(to: snapshot)
            } catch let error as APIError where error.unauthorized {
                throw error
            } catch {
                guard let snapshot = AppGroup.cachedSnapshot() else { throw error }
                return SentCommands.apply(to: snapshot)
            }
        case .demo:
            return AppGroup.cachedSnapshot() ?? DemoHome().snapshot
        case .signedOut:
            throw signedOut
        }
    }

    static func send(_ deviceId: String, _ command: DeviceCommand, pin: String? = nil) async throws {
        SentCommands.record(command, for: deviceId)
        do {
            try await deliver(deviceId, command, pin: pin)
        } catch {
            SentCommands.forget(command, for: deviceId)
            throw error
        }
    }

    private static func deliver(_ deviceId: String, _ command: DeviceCommand, pin: String?) async throws {
        if let store, let device = store.snapshot?.device(deviceId) {
            return try await store.send(device, command, pin: pin)
        }
        switch AppGroup.connection {
        case .server(let url): try await client(url).send(deviceId, command, pin: pin)
        case .demo: try await demo([PendingCommand(deviceId: deviceId, command: command)])
        case .signedOut: throw signedOut
        }
    }

    @discardableResult
    static func run(_ scene: HearthScene) async throws -> SceneRun {
        if let store { return try await store.run(scene) }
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

    private static var signedOut: APIError { APIError(status: 401, message: "Open Hearth and sign in first.") }

    private static func client(_ url: URL) -> APIClient { APIClient(server: url, token: Keychain.token()) }

    /// Keeps the change for the next intent and leaves it for the app's demo home, which takes it as it comes to the front.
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
