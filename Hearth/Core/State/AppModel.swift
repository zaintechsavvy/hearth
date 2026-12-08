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
    private(set) var background: SyncedBackground = .studio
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

    func signIn(server text: String, email: String, password: String) async throws {
        guard let url = APIClient.normalize(text) else { throw APIError(status: 0, message: "Enter your Hearth address, such as hearth.example.com.") }
        let (token, account) = try await APIClient(server: url, token: nil).signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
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
        background = .demo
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
        background = .studio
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
