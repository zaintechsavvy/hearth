import Foundation

/// What the app shares with its widgets, controls and extensions: which Hearth it is signed in to, and the last home it saw.
/// The token itself stays in the Keychain, under the same group.
enum AppGroup {
    static let id = "group.com.zaintechsavvy.hearth"

    enum Connection: Equatable, Sendable {
        case server(URL)
        case demo
        case signedOut
    }

    private static let serverKey = "server", demoKey = "demo", demoCommandsKey = "demoCommands"

    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }

    static var container: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) ?? URL.cachesDirectory
    }

    /// Without the group, as in a simulator build that lost its simulated entitlements, the extensions show the demo home.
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

    /// Commands an extension sent to the demo home, which lives in the app, for the app to replay as it comes to the front.
    static func queueDemo(_ command: PendingCommand) {
        let queued = (defaults.data(forKey: demoCommandsKey).flatMap { try? JSONDecoder().decode([PendingCommand].self, from: $0) } ?? []) + [command]
        defaults.set(try? JSONEncoder().encode(queued), forKey: demoCommandsKey)
    }

    static func takeDemoCommands() -> [PendingCommand] {
        guard let data = defaults.data(forKey: demoCommandsKey) else { return [] }
        defaults.removeObject(forKey: demoCommandsKey)
        return (try? JSONDecoder().decode([PendingCommand].self, from: data)) ?? []
    }

    static var snapshotURL: URL { container.appending(path: "home.json") }

    static func cachedSnapshot() -> HomeSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        return try? JSONDecoder().decode(HomeSnapshot.self, from: data)
    }

    static func cache(_ snapshot: HomeSnapshot) {
        try? JSONEncoder().encode(snapshot).write(to: snapshotURL, options: .atomic)
    }

    static func clearCache() {
        try? FileManager.default.removeItem(at: snapshotURL)
        try? FileManager.default.removeItem(at: activityURL)
    }

    private static var activityURL: URL { container.appending(path: "activity.json") }

    /// The demo home's latest Activity, which lives in the app, for the Activity widget while the app is closed.
    static func cachedActivity() -> [ActivityEntry] {
        (try? Data(contentsOf: activityURL)).flatMap { try? JSONDecoder().decode([ActivityEntry].self, from: $0) } ?? []
    }

    static func cache(_ activity: [ActivityEntry]) {
        try? JSONEncoder().encode(activity).write(to: activityURL, options: .atomic)
    }

    /// The speakers starred in Music, whose playing the Now Playing widget shows.
    static var favouriteSpeakers: [String] {
        get { defaults.stringArray(forKey: "favouriteSpeakers") ?? [] }
        set { defaults.set(newValue, forKey: "favouriteSpeakers") }
    }
}
