import Foundation
import Network
import Observation

/// Hearths on this network that answer the route's probe: the add-on on port 3000 of each Home Assistant advertising itself
/// over Bonjour, any Hearth advertising itself, and homeassistant.local until something more specific answers. Each Home
/// Assistant seen is kept too, at the address it advertises, for adding it as a connection.
@MainActor
@Observable
final class ServerFinder {
    struct Found: Identifiable, Equatable {
        let name: String
        let url: URL
        var id: URL { url }
    }

    private static let fallback = URL(string: "http://homeassistant.local:3000")!
    private static let homeAssistant = "_home-assistant._tcp", hearth = "_hearth._tcp"

    private(set) var found: [Found] = []
    private(set) var homeAssistants: [Found] = []
    @ObservationIgnored private var browsers: [NWBrowser] = []
    @ObservationIgnored private var connections: [NWConnection] = []
    @ObservationIgnored private var probes: [Task<Void, Never>] = []
    @ObservationIgnored private var tried: Set<URL> = []

    func start() {
        guard browsers.isEmpty else { return }
        offer(Self.fallback, name: "Home Assistant")
        for type in [Self.homeAssistant, Self.hearth] {
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: type, domain: nil), using: .tcp)
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                MainActor.assumeIsolated { results.forEach { self?.resolve($0, own: type == Self.hearth) } }
            }
            browser.start(queue: .main)
            browsers.append(browser)
        }
    }

    func stop() {
        browsers.forEach { $0.cancel() }
        connections.forEach { $0.cancel() }
        probes.forEach { $0.cancel() }
        browsers = []
        connections = []
        probes = []
        tried = []
        found = []
        homeAssistants = []
    }

    private func resolve(_ result: NWBrowser.Result, own: Bool) {
        guard case .service(let service, _, _, _) = result.endpoint else { return }
        let txt = if case .bonjour(let record) = result.metadata { record.dictionary } else { [String: String]() }
        let parameters = NWParameters.tcp
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let connection = NWConnection(to: result.endpoint, using: parameters)
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .ready:
                    self?.settle(connection.currentPath?.remoteEndpoint, service: service, txt: txt, own: own)
                    connection.cancel()
                case .waiting, .failed:
                    self?.settle(nil, service: service, txt: txt, own: own)
                    connection.cancel()
                case .cancelled:
                    connection.stateUpdateHandler = nil
                default:
                    break
                }
            }
        }
        connection.start(queue: .main)
        connections.append(connection)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if case .cancelled = connection.state { return }
            MainActor.assumeIsolated { self?.settle(nil, service: service, txt: txt, own: own) }
            connection.cancel()
        }
    }

    private func settle(_ remote: NWEndpoint?, service: String, txt: [String: String], own: Bool) {
        if !own { keep(remote, txt: txt) }
        if case .hostPort(let host, let port)? = remote, let address = Self.address(host) {
            offer(address, port: own ? port.rawValue : 3000, name: own ? service : txt["location_name"] ?? address)
        } else if !own, let advertised = txt["internal_url"].flatMap(URL.init(string:))?.host() {
            offer(advertised, port: 3000, name: txt["location_name"] ?? advertised)
        }
    }

    private func keep(_ remote: NWEndpoint?, txt: [String: String]) {
        let advertised = txt["internal_url"].flatMap(URL.init(string:)).flatMap { $0.host() == nil ? nil : $0 }
        let resolved = if case .hostPort(let host, let port)? = remote, let address = Self.address(host) { URL(string: "http://\(address):\(port.rawValue)") } else { URL?.none }
        guard let url = advertised ?? resolved, !homeAssistants.contains(where: { $0.url == url }) else { return }
        homeAssistants.append(Found(name: txt["location_name"] ?? "Home Assistant", url: url))
    }

    private func offer(_ host: String, port: UInt16, name: String) {
        guard let url = URL(string: "http://\(host):\(port)") else { return }
        offer(url, name: name)
    }

    private func offer(_ url: URL, name: String) {
        guard tried.insert(url).inserted else { return }
        probes.append(Task {
            guard await ServerRoute.answers(url), !Task.isCancelled else { return }
            if url == Self.fallback {
                guard found.isEmpty else { return }
            } else {
                found.removeAll { $0.url == Self.fallback }
            }
            found.append(Found(name: name, url: url))
        })
    }

    private static func address(_ host: NWEndpoint.Host) -> String? {
        switch host {
        case .ipv4(let address): "\(address)".split(separator: "%").first.map(String.init)
        case .name(let name, _): name
        default: nil
        }
    }
}
