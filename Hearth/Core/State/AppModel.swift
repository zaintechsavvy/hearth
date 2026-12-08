import Foundation
import Observation
import UIKit

/// Who is signed in, to which Hearth, and the home and background that go with it.
@MainActor
@Observable
final class AppModel {
    enum Phase {
        case signedOut
        case signedIn(Account)
        case demo
    }

    static let defaultServer = "https://hearth-kappa-six.vercel.app"
    private static let serverKey = "server", accountKey = "account", demoKey = "demo"

    private(set) var phase: Phase = .signedOut
    private(set) var store: HomeStore?
    private(set) var background: SyncedBackground = .lake
    private(set) var photo: UIImage?
    var server: String { UserDefaults.standard.string(forKey: Self.serverKey) ?? Self.defaultServer }

    init() {
        let defaults = UserDefaults.standard
        Keychain.share()
        if ProcessInfo.processInfo.arguments.contains("-demo") || defaults.bool(forKey: Self.demoKey) {
            startDemo()
        } else if Keychain.token() != nil, let data = defaults.data(forKey: Self.accountKey), let account = try? JSONDecoder().decode(Account.self, from: data) {
            begin(account)
        }
    }

    var client: APIClient? {
        guard case .signedIn = phase, let url = URL(string: server) else { return nil }
        return APIClient(server: url, token: Keychain.token())
    }

    var account: Account? {
        switch phase {
        case .signedIn(let account): account
        case .demo: Account(name: "Alex", email: "alex@example.com")
        case .signedOut: nil
        }
    }

    /// Signs in, or with a `name` makes a new account first, as the web's sign up does.
    func signIn(server text: String, name: String? = nil, email: String, password: String) async throws {
        guard let url = APIClient.normalize(text) else { throw APIError(status: 0, message: "Enter your Hearth address, such as hearth.example.com.") }
        let client = APIClient(server: url, token: nil), email = email.trimmingCharacters(in: .whitespaces)
        let (token, account) = if let name { try await client.signUp(name: name, email: email, password: password) } else { try await client.signIn(email: email, password: password) }
        Keychain.save(token)
        UserDefaults.standard.set(url.absoluteString, forKey: Self.serverKey)
        UserDefaults.standard.set(try? JSONEncoder().encode(account), forKey: Self.accountKey)
        HomeStore.clearCache()
        begin(account)
    }

    func startDemo() {
        UserDefaults.standard.set(true, forKey: Self.demoKey)
        let store = HomeStore(backend: .demo(DemoHome()))
        self.store = store
        background = .lake
        photo = nil
        phase = .demo
        AppGroup.publish(.demo)
    }

    func signOut() async {
        store?.stop()
        if let client {
            await Push.unregister(client)
            await client.signOut()
        }
        Keychain.clear()
        HomeStore.clearCache()
        UserDefaults.standard.removeObject(forKey: Self.accountKey)
        UserDefaults.standard.set(false, forKey: Self.demoKey)
        store = nil
        background = .lake
        photo = nil
        phase = .signedOut
        AppGroup.publish(.signedOut)
    }

    private func begin(_ account: Account) {
        phase = .signedIn(account)
        guard let client else { return }
        AppGroup.publish(.server(client.server))
        let store = HomeStore(backend: .server(client))
        store.onUnauthorized = { [weak self] in Task { await self?.signOut() } }
        self.store = store
        Task { await refreshAccount(client) }
    }

    private func refreshAccount(_ client: APIClient) async {
        do {
            guard let account = try await client.account() else { return await signOut() }
            phase = .signedIn(account)
            UserDefaults.standard.set(try? JSONEncoder().encode(account), forKey: Self.accountKey)
        } catch {}
        await loadBackground()
    }

    /// Shows a background at once and saves it for every screen this person signs in on, keeping what the app does not draw, such as saved gradients.
    func choose(_ next: SyncedBackground, gradient: JSONValue? = nil, photo image: UIImage? = nil) async throws {
        background = next
        if let image { photo = image } else if next.wallpaper != "photo" { photo = nil }
        guard let client else { return }
        var saved: [String: JSONValue] = [:]
        if case .object(let object)? = try? await client.savedBackground() { saved = object }
        var gradients: [JSONValue] = []
        if case .array(let list)? = saved["gradients"] { gradients = list }
        let ids = gradients.compactMap { (item: JSONValue) -> JSONValue? in if case .object(let made) = item { made["id"] } else { nil } }
        if case .object(let made)? = gradient, let id = made["id"], !ids.contains(id) { gradients.append(.object(made)) }
        saved["wallpaper"] = .string(next.wallpaper)
        saved["gradient"] = gradient ?? saved["gradient"] ?? .null
        saved["gradients"] = .array(gradients)
        saved["photo"] = next.photo.map { .object(["id": .string($0.id), "blur": .number($0.blur), "dim": .number($0.dim)]) } ?? saved["photo"] ?? .null
        saved["savedAt"] = nil
        try await client.change("background", "PUT", saved)
    }

    func loadBackground() async {
        guard let client, let saved = try? await client.background() else { return }
        background = saved
        if saved.wallpaper == "photo", let id = saved.photo?.id, let data = try? await client.photo(id) {
            photo = await Task.detached { UIImage(data: data)?.preparingForDisplay() }.value
        } else {
            photo = nil
        }
    }
}
