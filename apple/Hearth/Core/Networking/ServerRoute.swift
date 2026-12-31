import Foundation
import Network
import Synchronization

/// Tests are unauthenticated and bypass the cached route, cookies and URL cache.
enum HearthProbe: Sendable, Equatable {
    case ready, wrongService, dns, timeout, certificate, unreachable, offline, refused

    static func inspect(_ data: Data, _ response: URLResponse, expected: URL) -> Self {
        struct Manifest: Decodable { let name: String }
        guard let http = response as? HTTPURLResponse, let final = http.url,
              final.scheme == expected.scheme, final.host() == expected.host(), final.port == expected.port
        else { return .wrongService }
        if http.statusCode >= 500 { return .unreachable }
        guard http.statusCode == 200,
              (try? JSONDecoder().decode(Manifest.self, from: data))?.name == "Hearth"
        else { return .wrongService }
        return .ready
    }

    static func classify(_ error: URLError.Code) -> Self {
        if ServerProblem.certificateCodes.contains(error) || error == .secureConnectionFailed { return .certificate }
        switch error {
        case .cannotFindHost, .dnsLookupFailed: return .dns
        case .timedOut: return .timeout
        case .cannotConnectToHost: return .refused
        case .notConnectedToInternet: return .offline
        default: return .unreachable
        }
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 6
        return URLSession(configuration: config)
    }()

    static func run(_ url: URL, timeout: TimeInterval = 5) async -> Self {
        var request = URLRequest(url: url.appending(path: "manifest.webmanifest"),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.setValue("application/manifest+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            return inspect(data, response, expected: url)
        } catch let error as URLError { return classify(error.code) }
        catch { return .unreachable }
    }

    static func usesTailscale(_ url: URL?) -> Bool {
        guard let host = url?.host()?.lowercased() else { return false }
        if host.hasSuffix(".ts.net") { return true }
        let parts = host.split(separator: ".").compactMap { UInt8($0) }
        return parts.count == 4 && parts[0] == 100 && (64...127).contains(parts[1])
    }

    func message(for url: URL) -> String {
        let tail = Self.usesTailscale(url)
        switch self {
        case .ready: return "Hearth responded at this address."
        case .wrongService: return "This address didn’t return Hearth’s manifest. Check the host and port. The add-on normally uses port 3000."
        case .certificate: return "Secure connection failed. Check the HTTPS name and certificate."
        case .offline: return "This device is offline. Check Wi-Fi or cellular data."
        case .dns: return tail ? "Name not found. Check Tailscale, MagicDNS and the machine name." : "Name not found. Check the address and network."
        case .refused: return "Couldn’t connect to the service. Check the server and port."
        case .timeout, .unreachable: return tail ? "No reply. Check Tailscale on both devices and access to this port." : "No reply. Check the network and whether Hearth is running."
        }
    }
}

final class ServerRoute: Sendable {
    static let shared = ServerRoute()
    static let changed = Notification.Name("HearthNetworkPathChanged")
    static let connectionErrors: Set<URLError.Code> = [.timedOut, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost, .dnsLookupFailed, .notConnectedToInternet, .secureConnectionFailed]
    private static let awayKey = "awayServer", awayFoundKey = "awayServerFound"
    private struct Choice {
        let home: URL
        let away: URL?
        let base: URL
        let at = Date()
    }
    private struct State {
        var receivedInitialPath = false
        var generation = 0
        var choice: Choice?
    }
    private let state = Mutex(State())
    private let monitor = NWPathMonitor()
    private let readAway: @Sendable () -> URL?
    private let probe: @Sendable (URL, TimeInterval) async -> HearthProbe

    private convenience init() {
        self.init(readAway: { ServerRoute.away }, probe: { await HearthProbe.run($0, timeout: $1) })

        monitor.pathUpdateHandler = { [weak self] _ in
            guard let self else { return }
            let first = self.state.withLock { s in
                defer { s.receivedInitialPath = true }
                return !s.receivedInitialPath
            }
            guard !first else { return }
            self.forget()
            NotificationCenter.default.post(name: Self.changed, object: nil)
        }
        monitor.start(queue: .global(qos: .utility))
    }

    init(readAway: @escaping @Sendable () -> URL?,
         probe: @escaping @Sendable (URL, TimeInterval) async -> HearthProbe) {
        self.readAway = readAway
        self.probe = probe
    }

    static var away: URL? {
        get { AppGroup.defaults.string(forKey: awayKey).flatMap(URL.init(string:)) }
        set { AppGroup.defaults.set(newValue?.absoluteString, forKey: awayKey) }
    }

    static var awayFound: Bool {
        get { AppGroup.defaults.bool(forKey: awayFoundKey) }
        set { AppGroup.defaults.set(newValue, forKey: awayFoundKey) }
    }

    func base(for home: URL) -> URL {
        let away = readAway()
        return state.withLock { s in
            guard let c = s.choice, c.home == home, c.away == away else { return home }
            return c.base
        }
    }

    static func choose(home: URL, away: URL?, excluding: URL? = nil,
                       test: @Sendable (URL, TimeInterval) async -> HearthProbe) async throws -> URL {
        let alternate = away == home ? nil : away
        var result = HearthProbe.unreachable
        if home != excluding {
            result = await test(home, alternate == nil ? 5 : 1.5)
            try Task.checkCancellation()
            if result == .ready { return home }
        }
        if let alternate, alternate != excluding {
            result = await test(alternate, 5)
            try Task.checkCancellation()
            if result == .ready { return alternate }
        }
        // No successful route is cached. A later request can recover without re-entering anything.
        if result == .wrongService && alternate == nil { throw ServerProblem.notHearth }
        if result == .certificate { throw ServerProblem.certificate }
        throw ServerProblem.unreachable
    }

    func resolve(_ home: URL, excluding: URL? = nil) async throws -> URL {
        // VPN On Demand may bring the tunnel up during our first probe.
        // Recheck before sending any application request on the new path.
        do { return try await resolveOnce(home, excluding: excluding) }
        catch let error as URLError where error.code == .networkConnectionLost {
            try Task.checkCancellation()
            return try await resolveOnce(home, excluding: excluding)
        }
    }

    private func resolveOnce(_ home: URL, excluding: URL?) async throws -> URL {
        let away = readAway()
        let (generation, cached) = state.withLock { s -> (Int, URL?) in
            guard let c = s.choice, c.home == home, c.away == away, c.base != excluding,
                  Date().timeIntervalSince(c.at) < (c.base == home ? 120 : 30)
            else { return (s.generation, nil) }
            return (s.generation, c.base)
        }
        if let cached { return cached }
        let base: URL
        do {
            base = try await Self.choose(home: home, away: away, excluding: excluding, test: probe)
        } catch {
            try Task.checkCancellation()
            guard readAway() == away, state.withLock({ $0.generation == generation }) else {
                throw URLError(.networkConnectionLost)
            }
            throw error
        }
        guard readAway() == away, state.withLock({ s in
            guard s.generation == generation else { return false }
            s.choice = Choice(home: home, away: away, base: base)
            return true
        }) else { throw URLError(.networkConnectionLost) }
        return base
    }

    func forget() {
        state.withLock { s in s.generation &+= 1; s.choice = nil }
    }

    static func answers(_ url: URL) async -> Bool {
        await HearthProbe.run(url, timeout: 1.5) == .ready
    }
}

/// The optional address belongs to one home. Reconnecting and explicitly
/// clearing Away in Account settings are separate actions.
struct SavedRoute: Equatable {
    let home: URL?
    let away: URL?
    let discovered: Bool

    func connecting(to next: URL, optionalAway: URL?) -> Self {
        if next == home && (optionalAway == nil || optionalAway == away) { return self }
        return Self(home: next, away: optionalAway, discovered: false)
    }
}
