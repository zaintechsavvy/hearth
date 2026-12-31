import Foundation

/// The home as a notification's action reaches it: through the app's live store once it runs, otherwise straight to the
/// server with the shared token.
@MainActor
enum HomeService {
    static weak var store: HomeStore?

    static func send(_ deviceId: String, _ command: DeviceCommand) async throws {
        if let store, let device = store.snapshot?.device(deviceId) { return try await store.send(device, command) }
        guard !Device.isHomeKit(deviceId), case .server(let url) = AppGroup.connection else { return }
        try await APIClient(server: url, token: Keychain.token()).send(deviceId, command, pin: nil)
    }
}
