import Foundation

/// What the app shares with its notification service: which Hearth it is signed in to, and the last home it saw. The
/// token itself stays in the Keychain, under the same group.
enum AppGroup {
    static let id = "group.com.zaintechsavvy.hearth"

    enum Connection: Equatable, Sendable {
        case server(URL)
        case demo
        case signedOut
    }

    private static let serverKey = "server", demoKey = "demo"

    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }

    static var container: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) ?? URL.cachesDirectory
    }

    /// The demo home when the group is missing, as in a simulator build that lost its simulated entitlements.
    static var connection: Connection {
        #if targetEnvironment(simulator)
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) == nil { return .demo }
        #endif
        if defaults.bool(forKey: demoKey) { return .demo }
        guard let text = defaults.string(forKey: serverKey), let url = URL(string: text) else { return .signedOut }
        return .server(url)
    }

    static func publish(_ connection: Connection) {
        let defaults = defaults
        switch connection {
        case .server(let url): defaults.set(url.absoluteString, forKey: serverKey); defaults.set(false, forKey: demoKey)
        case .demo: defaults.removeObject(forKey: serverKey); defaults.set(true, forKey: demoKey)
        case .signedOut: defaults.removeObject(forKey: serverKey); defaults.set(false, forKey: demoKey)
        }
    }

    static var snapshotURL: URL { container.appending(path: "home.json") }
}
