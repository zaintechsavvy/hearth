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
        if let store, let device = store.snapshot?.device(deviceId) { return try await store.send(device, command, pin: pin) }
        switch AppGroup.connection {
        case .server(let url): try await client(url).send(deviceId, command, pin: pin)
        case .demo: try await demo { $0.apply(command, to: deviceId) }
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
            try await demo { snapshot in for action in scene.actions { if let command = action.command { snapshot.apply(command, to: action.deviceId) } } }
            return SceneRun(ran: scene.actions.count, failed: [])
        case .signedOut:
            throw signedOut
        }
    }

    private static var signedOut: APIError { APIError(status: 401, message: "Open Hearth and sign in first.") }

    private static func client(_ url: URL) -> APIClient { APIClient(server: url, token: Keychain.token()) }

    private static func demo(_ change: (inout HomeSnapshot) -> Void) async throws {
        var snapshot = try await snapshot()
        change(&snapshot)
        AppGroup.cache(snapshot)
    }
}

private extension HomeSnapshot {
    /// The demo home's covers finish moving at once, as `DemoHome.send` has them.
    mutating func apply(_ command: DeviceCommand, to id: String) {
        guard let index = devices.firstIndex(where: { $0.id == id }) else { return }
        var next = devices[index].applying(command)
        if case .cover(var cover) = next, cover.state == "opening" || cover.state == "closing" {
            cover.state = cover.state == "opening" ? "open" : "closed"
            cover.position = cover.state == "open" ? 100 : 0
            next = .cover(cover)
        }
        devices[index] = next
    }
}
