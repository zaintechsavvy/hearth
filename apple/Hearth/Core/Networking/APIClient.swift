import Foundation
import UIKit

struct APIError: LocalizedError, Sendable {
    var status: Int
    var message: String
    var asleep = false

    var errorDescription: String? { message }
    var unauthorized: Bool { status == 401 }
}

enum ServerProblem: LocalizedError {
    case unreachable, notHearth, certificate

    static let certificateCodes: Set<URLError.Code> = [.serverCertificateUntrusted, .serverCertificateHasUnknownRoot, .serverCertificateHasBadDate, .serverCertificateNotYetValid]

    var errorDescription: String? {
        switch self {
        case .unreachable: "Can't reach this address. Check the network or connect Tailscale for remote access."
        case .notHearth: "Something answered at this address, but it isn't a Hearth."
        case .certificate: "This device doesn't trust this Hearth's certificate. Check the HTTPS address and certificate."
        }
    }
}

/// Talks to a Hearth server with a better-auth bearer token. Cookies are off, so the server's origin check never applies.
struct APIClient: Sendable {
    let server: URL
    let token: String?

    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    static let streamSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = .infinity
        return URLSession(configuration: config)
    }()

    /// Camera stills: never answered from or revalidated against a cache, with room for every camera on screen at once.
    static let stillSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpMaximumConnectionsPerHost = 12
        config.timeoutIntervalForRequest = 10
        return URLSession(configuration: config)
    }()

    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()
    private static let pathAllowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))

    static func normalize(_ text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = (text.range(of: #"^[^/]+:\d+(/|$)"#, options: .regularExpression) == nil ? "https://" : "http://") + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), let host = url.host(), !host.isEmpty, ["http","https"].contains(url.scheme?.lowercased() ?? ""), url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return nil }
        return url
    }

    func request(_ path: String, method: String = "GET", body: Data? = nil, headers: [String: String] = [:]) -> URLRequest {
        var request = URLRequest(url: URL(string: server.absoluteString + path)!)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        return request
    }

    /// Defense in depth for nested tile options, scene actions and stale callers.
    static func checkDeviceBoundary(_ request: URLRequest) throws {
        let url = request.url?.absoluteString.removingPercentEncoding?.lowercased() ?? ""
        let blocked = APIError(status: 0, message: "Hearth can’t send this Apple Home information.")
        if url.contains("homekit:") || url.contains("/api/v1/homekit/") || url.contains("/api/v1/activity/apple-home") {
            throw blocked
        }
        guard let body = request.httpBody, !body.isEmpty,
              request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("image/") != true else { return }
        if let json = try? JSONDecoder().decode(JSONValue.self, from: body), LocalAppleHome.containsReference(json),
           !SharedAppleLink.permits(request, json: json) {
            throw blocked
        }
    }

    /// The request sent to whichever of the home and away addresses answers from here.
    func routed(_ request: URLRequest, excluding: URL? = nil) async throws -> URLRequest {
        try Self.checkDeviceBoundary(request)
        let base = try await ServerRoute.shared.resolve(server, excluding: excluding)
        guard base != server, let url = request.url?.absoluteString, url.hasPrefix(server.absoluteString) else { return request }
        var request = request
        request.url = URL(string: base.absoluteString + url.dropFirst(server.absoluteString.count))
        return request
    }

    private func send(_ request: URLRequest, on session: URLSession) async throws -> (Data, URLResponse) {
        let sent = try await routed(request)
        let failedBase = sent.url == request.url ? server : ServerRoute.away
        do {
            let reply = try await session.data(for: sent)
            guard (reply.1 as? HTTPURLResponse)?.statusCode == 404,
                  let failedBase, request.httpMethod == "GET",
                  !(await ServerRoute.answers(failedBase)) else { return reply }
            ServerRoute.shared.forget()
        } catch let error as URLError where ServerRoute.connectionErrors.contains(error.code) {
            ServerRoute.shared.forget()
            // Don't replay a command that could already have reached the home.
            guard request.httpMethod == "GET", ServerRoute.away != nil else { throw error }
        }
        let retry = try await routed(request, excluding: failedBase)
        guard retry.url != sent.url else { throw ServerProblem.unreachable }
        return try await session.data(for: retry)
    }

    private func data(_ request: URLRequest, on session: URLSession = Self.session) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await send(request, on: session)
        guard let http = response as? HTTPURLResponse else { throw APIError(status: 0, message: "Hearth did not answer.") }
        guard (200..<300).contains(http.statusCode) else {
            let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let message = body?["error"] as? String ?? body?["message"] as? String
            throw APIError(status: http.statusCode, message: message ?? (http.statusCode == 401 ? "Sign in to continue." : "Hearth answered with an error (\(http.statusCode))."), asleep: body?["asleep"] as? Bool == true)
        }
        return (data, http)
    }

    func get<T: Decodable>(_ path: String, as type: T.Type = T.self) async throws -> T {
        try Self.decoder.decode(T.self, from: try await data(request(path)).0)
    }

    @discardableResult
    func post(_ path: String, _ body: some Encodable, timeout: TimeInterval? = nil) async throws -> Data {
        var request = request(path, method: "POST", body: try Self.encoder.encode(body))
        if let timeout { request.timeoutInterval = timeout }
        return try await data(request).0
    }

    /// An image the server names: its own paths with the bearer token, anywhere else, such as Spotify's covers, without it.
    func image(_ address: String) async throws -> Data {
        if address.hasPrefix("/") { return try await data(request(address)).0 }
        guard let url = URL(string: address), url.scheme == "https" else { throw APIError(status: 0, message: "Not an image address.") }
        return try await Self.session.data(from: url).0
    }

    static func query(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: pathAllowed) ?? value }

    func home(fresh: Bool = false) async throws -> HomeSnapshot { try await get(fresh ? "/api/home?fresh=1" : "/api/home") }

    func send(_ deviceId: String, _ command: DeviceCommand, pin: String?) async throws {
        let id = deviceId.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? deviceId
        _ = try await data(request("/api/devices/\(id)", method: "POST", body: try Self.encoder.encode(command), headers: pin.map { ["X-Hearth-Pin": $0] } ?? [:]))
    }

    func runScene(_ id: String) async throws -> SceneRun {
        let path = "/api/scenes/\(id.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? id)"
        return try Self.decoder.decode(SceneRun.self, from: try await data(request(path, method: "POST")).0)
    }

    /// Runs one of the server actions the web calls, through `/api/v1/actions`, returning the id of anything it made.
    func perform(_ name: String, _ args: [JSONValue]) async throws -> String? {
        struct Body: Encodable { var args: [JSONValue] }
        struct Reply: Decodable { var id: String? }
        let reply = try await data(request("/api/v1/actions/\(name)", method: "POST", body: try Self.encoder.encode(Body(args: args))))
        return (try? Self.decoder.decode(Reply.self, from: reply.0))?.id
    }

    func automations() async throws -> AutomationList { try await get("/api/automations") }

    func background() async throws -> SyncedBackground? { try await get("/api/v1/background") }

    func photo(_ id: String) async throws -> Data { try await data(request("/api/backgrounds/\(id)")).0 }

    static func escape(_ part: String) -> String { part.addingPercentEncoding(withAllowedCharacters: pathAllowed) ?? part }

    func download(_ path: String) async throws -> Data { try await data(request(path)).0 }

    func still(_ path: String) async throws -> Data { try await data(request(path), on: Self.stillSession).0 }

    /// The address and headers for a player that fetches on its own, such as AVPlayer reading an HLS playlist.
    func playable(_ path: String) -> (url: URL, headers: [String: String]) {
        (URL(string: ServerRoute.shared.base(for: server).absoluteString + path)!, token.map { ["Authorization": "Bearer \($0)"] } ?? [:])
    }

    /// Starts an integration camera's HLS and returns the playlist's path, which Hearth relays.
    func cameraPlaylist(_ deviceId: String) async throws -> String {
        struct Reply: Decodable { var playlist: String }
        return try Self.decoder.decode(Reply.self, from: try await data(request("/api/devices/\(Self.escape(deviceId))/camera/hls", method: "POST")).0).playlist
    }

    /// Tells Hearth this screen saw a ring, so it keeps a picture from the doorbell's camera.
    func reportRing(_ deviceId: String, at: String) async throws {
        _ = try await data(request("/api/doorbell", method: "POST", body: try Self.encoder.encode(["deviceId": deviceId, "at": at])))
    }

    func account() async throws -> Account? {
        struct Session: Decodable { var user: Account }
        return try await get("/api/auth/get-session", as: Session?.self)?.user
    }

    /// Signs in with email and password and returns the signed session token from better-auth's `set-auth-token` header.
    func signIn(email: String, password: String) async throws -> (token: String, account: Account) {
        struct Body: Encodable { var email: String; var password: String }
        struct Reply: Decodable { var user: Account }
        let (body, response) = try await data(request("/api/auth/sign-in/email", method: "POST", body: try Self.encoder.encode(Body(email: email, password: password))))
        guard let token = response.value(forHTTPHeaderField: "set-auth-token") else {
            throw APIError(status: 0, message: "This Hearth server is too old for the app. Update it, then sign in again.")
        }
        return (token, try Self.decoder.decode(Reply.self, from: body).user)
    }

    /// Sets the signed-in person's display name through better-auth's `update-user`.
    func updateName(_ name: String) async throws {
        _ = try await data(request("/api/auth/update-user", method: "POST", body: try Self.encoder.encode(["name": name])))
    }

    /// Whether `server` answers as a Hearth, which its web manifest says without an account.
    static func check(_ server: URL) async throws(ServerProblem) {
        switch await HearthProbe.run(server) {
        case .ready: return
        case .wrongService: throw .notHearth
        case .certificate: throw .certificate
        default: throw .unreachable
        }
    }

    func saveLayout(pageId: String, tiles: [SavedTile]) async throws {
        struct Body: Encodable { var pageId: String; var tiles: [SavedTile] }
        _ = try await data(request("/api/v1/layout", method: "PUT", body: try Self.encoder.encode(Body(pageId: pageId, tiles: tiles))))
    }

    func templates() async throws -> [LayoutTemplate] { try await get("/api/v1/templates") }

    /// `POST` adds `{ name }`, `PATCH` renames `{ from, to }`, `PUT` orders `{ order }`, and `DELETE` removes `{ name }`.
    func rooms(_ method: String, _ body: [String: JSONValue]) async throws {
        _ = try await data(request("/api/v1/rooms", method: method, body: try Self.encoder.encode(body)))
    }

    func cameraSnapshot(_ id: String) async throws -> Data {
        try await data(request("/api/cameras/\(id.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? id)/snapshot")).0
    }

    /// Registers this install's APNs token, or with `register: false` forgets it. A server that pushes says what it sends.
    @discardableResult
    func pushToken(_ token: String, environment: String, register: Bool = true) async throws -> ServerPush? {
        let body: [String: String] = register ? ["token": token, "environment": environment, "bundleId": Bundle.main.bundleIdentifier ?? "", "label": await UIDevice.current.name] : ["token": token]
        let reply = try await data(request("/api/v1/push/apns", method: register ? "POST" : "DELETE", body: try Self.encoder.encode(body))).0
        return try? Self.decoder.decode(ServerPush.self, from: reply)
    }

    /// Sends a change to `/api/v1/<path>` with a JSON body and returns what it made.
    @discardableResult
    func change(_ path: String, _ method: String, _ body: [String: JSONValue] = [:]) async throws -> ActionReply {
        try Self.decoder.decode(ActionReply.self, from: try await data(request("/api/v1/\(path)", method: method, body: try Self.encoder.encode(body))).0)
    }

    func settings() async throws -> HomeSettings { try await get("/api/v1/settings") }

    /// The background exactly as saved, so saving it back keeps the fields the app does not draw, such as saved gradients.
    func savedBackground() async throws -> JSONValue { try await get("/api/v1/background") }

    func uploadPhoto(_ jpeg: Data, width: Int, height: Int) async throws -> String {
        struct Reply: Decodable { var id: String }
        var request = request("/api/backgrounds", method: "POST", body: jpeg, headers: ["X-Image-Width": String(width), "X-Image-Height": String(height)])
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        return try Self.decoder.decode(Reply.self, from: try await data(request).0).id
    }

    func activity(before: String?, category: String? = nil, room: String? = nil) async throws -> ActivityPage {
        var query = URLComponents()
        query.queryItems = [("before", before), ("category", category), ("room", room)].compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
        return try await get("/api/activity?\(query.percentEncodedQuery ?? "")")
    }

    func assistant() async throws -> AssistantStatus { try await get("/api/assistant") }

    func ask(_ messages: [AssistantTurn]) async throws -> AssistantReply {
        struct Body: Encodable { var messages: [AssistantTurn] }
        return try Self.decoder.decode(AssistantReply.self, from: try await data(request("/api/assistant", method: "POST", body: try Self.encoder.encode(Body(messages: messages)))).0)
    }

    func signUp(name: String, email: String, password: String) async throws -> (token: String, account: Account) {
        struct Body: Encodable { var name: String; var email: String; var password: String }
        struct Reply: Decodable { var user: Account }
        let (body, response) = try await data(request("/api/auth/sign-up/email", method: "POST", body: try Self.encoder.encode(Body(name: name, email: email, password: password))))
        guard let token = response.value(forHTTPHeaderField: "set-auth-token") else { throw APIError(status: 0, message: "This Hearth server is too old for the app. Update it, then sign in again.") }
        return (token, try Self.decoder.decode(Reply.self, from: body).user)
    }

    func changePassword(from current: String, to next: String) async throws {
        struct Body: Encodable { var currentPassword: String; var newPassword: String; var revokeOtherSessions: Bool }
        _ = try await data(request("/api/auth/change-password", method: "POST", body: try Self.encoder.encode(Body(currentPassword: current, newPassword: next, revokeOtherSessions: false))))
    }

    func deleteAccount(password: String) async throws {
        _ = try await data(request("/api/auth/delete-user", method: "POST", body: try Self.encoder.encode(["password": password])))
    }

    func acceptInvite(_ token: String) async throws {
        try await post("/api/v1/household/invites/accept", ["token": token])
    }

    /// A two-minute link that starts Home Assistant sign-in for this account and ends at `hearth://ha-connected`.
    func homeAssistantSignIn(address: String) async throws -> URL {
        struct Reply: Decodable { var url: URL }
        return try Self.decoder.decode(Reply.self, from: try await post("/api/v1/integrations/home-assistant", ["url": address])).url
    }

    func signOut() async {
        _ = try? await data(request("/api/auth/sign-out", method: "POST", body: Data("{}".utf8)))
    }
}
