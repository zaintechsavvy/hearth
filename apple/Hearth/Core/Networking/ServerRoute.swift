import Foundation
import Network
import Synchronization

/// Which of a Hearth's addresses answers from where this device is: the home address first, given a moment, then the away
/// address. The choice holds until the network changes or a request can't connect, and one older than a few minutes is
/// checked again behind the requests that go on using it.
final class ServerRoute: Sendable {
    private struct Choice {
        var home: URL
        var base: URL
        var path: String
        var at: Date
    }

    static let shared = ServerRoute()
    static let connectionErrors: Set<URLError.Code> = [.timedOut, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost, .dnsLookupFailed, .notConnectedToInternet, .secureConnectionFailed]
    private static let awayKey = "awayServer", awayFoundKey = "awayServerFound"
    private static let trusted: TimeInterval = 300

    private let chosen = Mutex<Choice?>(nil)
    private let path = Mutex("")
    private let monitor = NWPathMonitor()

    private static let probe: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 1.5
        config.timeoutIntervalForResource = 1.5
        return URLSession(configuration: config)
    }()

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in self?.path.withLock { $0 = Self.signature(path) } }
        monitor.start(queue: .global(qos: .utility))
    }

    static var away: URL? {
        get { AppGroup.defaults.string(forKey: awayKey).flatMap(URL.init(string:)) }
        set { AppGroup.defaults.set(newValue?.absoluteString, forKey: awayKey) }
    }

    /// Whether the away address is the one the server found, which a newer one replaces, rather than one typed in.
    static var awayFound: Bool {
        get { AppGroup.defaults.bool(forKey: awayFoundKey) }
        set { AppGroup.defaults.set(newValue, forKey: awayFoundKey) }
    }

    func base(for home: URL) -> URL {
        chosen.withLock { $0?.home == home ? $0?.base : nil } ?? home
    }

    func resolve(_ home: URL) async -> URL {
        let path = path.withLock { $0 }
        let (base, recheck) = chosen.withLock { choice -> (URL?, Bool) in
            guard let current = choice, current.home == home, current.path == path else { return (nil, false) }
            guard Date().timeIntervalSince(current.at) > Self.trusted else { return (current.base, false) }
            choice?.at = Date()
            return (current.base, true)
        }
        guard let base else { return await probe(home, on: path) }
        if recheck { Task.detached(priority: .utility) { await self.probe(home, on: path) } }
        return base
    }

    func forget() { chosen.withLock { $0 = nil } }

    @discardableResult
    private func probe(_ home: URL, on path: String) async -> URL {
        var base = home
        if let away = Self.away, away != home, !(await Self.answers(home)) { base = away }
        chosen.withLock { $0 = Choice(home: home, base: base, path: path, at: Date()) }
        return base
    }

    private static func signature(_ path: NWPath) -> String {
        "\(path.status)|" + path.availableInterfaces.map { "\($0.type)\($0.name)" }.joined(separator: ",") + "|" + path.gateways.map { "\($0)" }.joined(separator: ",")
    }

    static func answers(_ url: URL) async -> Bool {
        (try? await probe.data(from: url.appending(path: "manifest.webmanifest")).1 as? HTTPURLResponse) != nil
    }
}
