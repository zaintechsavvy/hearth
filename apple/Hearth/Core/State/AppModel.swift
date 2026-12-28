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

    /// How this launch's account arrived, which decides whether its first run asks for a name.
    enum Arrival { case signedIn, created }

    private static let serverKey = "server", accountKey = "account", demoKey = "demo", backgroundKey = "background", unsavedKey = "backgroundUnsaved", setUpKey = "setUp"
    private static var photoURL: URL { URL.cachesDirectory.appending(path: "background-photo") }

    private(set) var phase: Phase = .signedOut
    private(set) var store: HomeStore?
    private(set) var background: SyncedBackground = .standard
    private(set) var photo: UIImage?
    private(set) var arrival: Arrival?
    /// A Hearth a link or QR code offered, for the server step to fill in.
    var offeredServer: URL?
    /// What became of joining a home through an invite, shown once.
    var joinOutcome: (joined: Bool, message: String)?
    private var invite: String?
    private var picks = 0
    private var setUps = Set(UserDefaults.standard.stringArray(forKey: AppModel.setUpKey) ?? [])
    var server: String { UserDefaults.standard.string(forKey: Self.serverKey) ?? "" }
    private(set) var away = ServerRoute.away?.absoluteString ?? ""
    private(set) var awayFound = ServerRoute.awayFound
    /// Whether the server offered an away address when its settings last loaded, unknown until they do.
    private(set) var awayOffered: Bool?
    /// Whether the saved Hearth answers, but not as a Hearth: its API is gone, as when the address now serves something else.
    private(set) var serverLost = false

    init() {
        let defaults = UserDefaults.standard
        Keychain.share()
        if defaults.bool(forKey: Self.demoKey) {
            startDemo()
        } else if Keychain.token() != nil, let data = defaults.data(forKey: Self.accountKey), let account = try? JSONDecoder().decode(Account.self, from: data) {
            begin(account)
        } else {
            restoreBackground()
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

    /// Keeps the address of a Hearth that answered, so the next sign in starts from it.
    func remember(server url: URL, away: URL?) {
        UserDefaults.standard.set(url.absoluteString, forKey: Self.serverKey)
        remember(away: away)
    }

    func remember(away: URL?, found: Bool = false) {
        ServerRoute.away = away
        ServerRoute.awayFound = found
        ServerRoute.shared.forget()
        self.away = away?.absoluteString ?? ""
        awayFound = found
    }

    /// Asks the server for the away address it finds, as its settings carry it.
    func checkAway() async {
        guard let client, let settings = try? await client.settings() else { return }
        offer(away: settings.awayAddress)
    }

    /// Takes the away address the server found, unless one was typed in.
    func offer(away offered: String?) {
        guard case .signedIn = phase else { return }
        let url = offered.flatMap(APIClient.normalize)
        awayOffered = url != nil
        guard let url, away.isEmpty || awayFound && away != url.absoluteString else { return }
        remember(away: url, found: true)
    }

    /// Takes a `hearth://` link: one to a Hearth fills in the server step, and an invite is accepted once someone is signed in.
    func open(_ link: HearthLink) {
        if case .join(_, let token) = link { invite = token }
        guard case .signedIn = phase else {
            offeredServer = link.server
            return
        }
        Task { await acceptInvite() }
    }

    private func acceptInvite() async {
        guard let token = invite, let client else { return }
        invite = nil
        do {
            try await client.acceptInvite(token)
            await store?.refresh()
            joinOutcome = (true, "You joined the home.")
        } catch {
            joinOutcome = (false, error.localizedDescription)
        }
    }

    /// Signs in, or makes a new account first with no name, which the first run then asks for.
    func signIn(server url: URL, creating: Bool, email: String, password: String) async throws {
        let client = APIClient(server: url, token: nil), email = email.trimmingCharacters(in: .whitespaces)
        let (token, account) = if creating { try await client.signUp(name: "", email: email, password: password) } else { try await client.signIn(email: email, password: password) }
        Keychain.save(token)
        UserDefaults.standard.set(url.absoluteString, forKey: Self.serverKey)
        UserDefaults.standard.set(try? JSONEncoder().encode(account), forKey: Self.accountKey)
        UserDefaults.standard.set(false, forKey: Self.demoKey)
        if UserDefaults.standard.data(forKey: Self.backgroundKey) != nil { UserDefaults.standard.set(try? JSONEncoder().encode(JSONValue.null), forKey: Self.unsavedKey) }
        leaveHome()
        arrival = creating ? .created : .signedIn
        begin(account)
    }

    /// Whether the account signed in has a name of its own, rather than none or its email's.
    var named: Bool {
        guard let account else { return false }
        let name = account.name.trimmingCharacters(in: .whitespaces)
        return !name.isEmpty && name != account.email && name != account.email.split(separator: "@").first.map(String.init)
    }

    func rename(_ name: String) async throws {
        guard let client, case .signedIn(var account) = phase else { return }
        try await client.updateName(name)
        account.name = name
        phase = .signedIn(account)
        UserDefaults.standard.set(try? JSONEncoder().encode(account), forKey: Self.accountKey)
        await refreshAccount(client)
    }

    /// Whether the launch splash may open onto the app: at once onto sign in or a first run, otherwise once the home is ready.
    var homeReady: Bool {
        guard let store, !serverLost, !needsSetup else { return true }
        return store.ready
    }

    /// Whether this account on this Hearth has its first run ahead. It is kept per server and user, so each person on each
    /// Hearth sees it once on this device, and the demo never does.
    var needsSetup: Bool { setUpID.map { !setUps.contains($0) } ?? false }

    func finishSetup() {
        arrival = nil
        guard let id = setUpID else { return }
        setUps.insert(id)
        UserDefaults.standard.set(setUps.sorted(), forKey: Self.setUpKey)
    }

    private var setUpID: String? {
        guard case .signedIn(let account) = phase else { return nil }
        return "\(server) \(account.id ?? account.email)"
    }

    func startDemo() {
        UserDefaults.standard.set(true, forKey: Self.demoKey)
        leaveHome()
        let store = HomeStore(backend: .demo(DemoHome()))
        self.store = store
        background = .standard
        photo = nil
        restoreBackground()
        phase = .demo
        AppGroup.publish(.demo)
    }

    func signOut() async {
        if let client {
            await Push.unregister(client)
            await client.signOut()
        }
        Keychain.clear()
        leaveHome()
        UserDefaults.standard.removeObject(forKey: Self.backgroundKey)
        UserDefaults.standard.removeObject(forKey: Self.unsavedKey)
        try? FileManager.default.removeItem(at: Self.photoURL)
        UserDefaults.standard.removeObject(forKey: Self.accountKey)
        UserDefaults.standard.set(false, forKey: Self.demoKey)
        background = .standard
        photo = nil
        arrival = nil
        phase = .signedOut
        AppGroup.publish(.signedOut)
    }

    /// Drops the home on screen and everything it left on the device, so the next home, demo or real, starts from nothing of it.
    private func leaveHome() {
        store?.stop()
        store = nil
        HomeStore.clearCache()
        UserDefaults.standard.removeObject(forKey: "librarySource")
        DemoSettings.reset()
    }

    private func begin(_ account: Account) {
        phase = .signedIn(account)
        guard let client else { return }
        AppGroup.publish(.server(client.server))
        restoreBackground()
        let store = HomeStore(backend: .server(client))
        store.onUnauthorized = { [weak self] in Task { await self?.signOut() } }
        store.onRead = { [weak self] failure in Task { await self?.check(failure) } }
        self.store = store
        awayOffered = nil
        serverLost = false
        Task { await refreshAccount(client) }
        Task { await checkAway() }
        if invite != nil { Task { await acceptInvite() } }
    }

    /// A 404 for the home, or a failure from an address whose manifest is not a Hearth's, means the saved address no longer
    /// runs one. An address that can't be reached says nothing, since it is only away from home or offline.
    private func check(_ failure: (any Error)?) async {
        guard let failure else { serverLost = false; return }
        if let failure = failure as? URLError, ServerRoute.connectionErrors.contains(failure.code) { return }
        if (failure as? APIError)?.status == 404 { serverLost = true; return }
        guard let url = URL(string: server) else { return }
        do throws(ServerProblem) { try await APIClient.check(url) } catch { if case .notHearth = error { serverLost = true } }
    }

    /// Moves this sign in to the Hearth just remembered, which works when the session carried over, as when the same Hearth
    /// moved address. Otherwise the new Hearth needs signing in to.
    func moveSession() async -> Bool {
        guard case .signedIn = phase, let client, let account = try? await client.account() else { return false }
        leaveHome()
        begin(account)
        return true
    }

    private func refreshAccount(_ client: APIClient) async {
        do {
            guard let account = try await client.account() else { return await signOut() }
            phase = .signedIn(account)
            UserDefaults.standard.set(try? JSONEncoder().encode(account), forKey: Self.accountKey)
        } catch {}
        await loadBackground()
    }

    /// Shows a background at once, keeps it on this device, and saves it for every screen this person signs in on, keeping
    /// what the app does not draw, such as saved gradients. Until the server has it, it stays unsaved and wins over the server's.
    func choose(_ next: SyncedBackground, gradient: JSONValue? = nil, photo image: UIImage? = nil) async throws {
        picks += 1
        let pick = picks
        background = next
        if let image { photo = image } else if next.wallpaper != "photo" { photo = nil }
        UserDefaults.standard.set(try? JSONEncoder().encode(next), forKey: Self.backgroundKey)
        if let data = image?.jpegData(compressionQuality: 0.9) { try? data.write(to: Self.photoURL, options: .atomic) }
        guard let client else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(gradient ?? .null), forKey: Self.unsavedKey)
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
        if pick == picks { UserDefaults.standard.removeObject(forKey: Self.unsavedKey) }
    }

    /// Brings back the last background and photo before the server answers, so a launch never flashes the default.
    private func restoreBackground() {
        guard let data = UserDefaults.standard.data(forKey: Self.backgroundKey), let saved = try? JSONDecoder().decode(SyncedBackground.self, from: data) else { return }
        if saved.wallpaper == "photo" {
            guard let image = UIImage(contentsOfFile: Self.photoURL.path()) else { return }
            photo = image
        }
        background = saved
    }

    /// Sends a background the server never got, or else swaps in the server's once its photo is ready, fetching the photo only
    /// when it changed, so waking up redraws nothing. A pick made while the server answers wins.
    func loadBackground() async {
        guard let client else { return }
        if let data = UserDefaults.standard.data(forKey: Self.unsavedKey), let gradient = try? JSONDecoder().decode(JSONValue.self, from: data) {
            try? await choose(background, gradient: gradient == .null ? nil : gradient)
            return
        }
        let pick = picks
        guard let saved = try? await client.background(), pick == picks else { return }
        if saved.wallpaper == "photo", let id = saved.photo?.id {
            if photo == nil || id != background.photo?.id {
                guard let data = try? await client.photo(id), let image = await Task.detached(operation: { UIImage(data: data)?.preparingForDisplay() }).value, pick == picks else { return }
                try? data.write(to: Self.photoURL, options: .atomic)
                photo = image
            }
        } else {
            photo = nil
        }
        if saved != background { background = saved }
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: Self.backgroundKey)
    }
}
