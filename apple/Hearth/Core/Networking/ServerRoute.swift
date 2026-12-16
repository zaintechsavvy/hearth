import Foundation
import Network
import Synchronization

/// Which of a Hearth's addresses answers from where this device is: the home address first, given a moment, then the away
/// address. The choice holds until the network changes or a request can't connect.
final class ServerRoute: Sendable {
    static let shared = ServerRoute()
    static let connectionErrors: Set<URLError.Code> = [.timedOut, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost, .dnsLookupFailed, .notConnectedToInternet, .secureConnectionFailed]
    private static let awayKey = "awayServer"

    private let chosen = Mutex<(home: URL, base: URL)?>(nil)
    private let monitor = NWPathMonitor()

    private static let probe: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 1.5
        config.timeoutIntervalForResource = 1.5
        return URLSession(configuration: config)
    }()

    private init() {
        monitor.pathUpdateHandler = { [weak self] _ in self?.forget() }
        monitor.start(queue: .global(qos: .utility))
    }

    static var away: URL? {
        get { AppGroup.defaults.string(forKey: awayKey).flatMap(URL.init(string:)) }
        set { AppGroup.defaults.set(newValue?.absoluteString, forKey: awayKey) }
    }

    func base(for home: URL) -> URL {
        chosen.withLock { $0?.home == home ? $0?.base : nil } ?? home
    }

    func resolve(_ home: URL) async -> URL {
        if let base = chosen.withLock({ $0?.home == home ? $0?.base : nil }) { return base }
        var base = home
        if let away = Self.away, away != home, !(await Self.answers(home)) { base = away }
        chosen.withLock { $0 = (home, base) }
        return base
    }

    func forget() { chosen.withLock { $0 = nil } }

    private static func answers(_ url: URL) async -> Bool {
        (try? await probe.data(from: url.appending(path: "manifest.webmanifest")).1 as? HTTPURLResponse) != nil
    }
}
