import Foundation
import Observation

/// Settings as the server has them, and each change sent through `/api/v1`, or made on the device in the demo home.
@MainActor
@Observable
final class SettingsModel {
    let store: HomeStore
    private(set) var settings: HomeSettings?
    var error: String?

    init(store: HomeStore) { self.store = store }

    var demo: Bool { store.isDemo }

    static let demoNote = "Sign in to connect your own home."

    func load() async {
        switch store.backend {
        case .demo:
            var settings = DemoSettings.shared.settings
            settings.pages = store.snapshot?.pages.map { .init(id: $0.id, name: $0.name) } ?? settings.pages
            self.settings = settings
        case .server(let client):
            do { settings = try await client.settings() } catch { self.error = error.localizedDescription }
        }
    }

    /// Sends a change, or makes `demo` happen on the device, then shows settings and the home as they now are.
    @discardableResult
    func send(_ path: String, _ method: String, _ body: [String: JSONValue] = [:], demo: (inout HomeSettings) throws -> Void = { _ in }) async -> ActionReply? {
        do {
            var reply = ActionReply()
            switch store.backend {
            case .demo:
                try? await Task.sleep(for: .milliseconds(150))
                try demo(&DemoSettings.shared.settings)
            case .server(let client):
                reply = try await client.change(path, method, body)
            }
            error = nil
            await load()
            await store.refresh()
            return reply
        } catch {
            Haptics.error()
            self.error = error.localizedDescription
            return nil
        }
    }
}
