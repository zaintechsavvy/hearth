import Foundation

struct APIError: LocalizedError, Sendable {
    var status: Int
    var message: String

    var errorDescription: String? { message }
    var unauthorized: Bool { status == 401 }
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

    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()
    private static let pathAllowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))

    static func normalize(_ text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "https://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), url.host != nil else { return nil }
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

    private func data(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await Self.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError(status: 0, message: "Hearth did not answer.") }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? Self.decoder.decode([String: String].self, from: data))?["error"] ?? (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String
            throw APIError(status: http.statusCode, message: message ?? (http.statusCode == 401 ? "Sign in to continue." : "Hearth answered with an error (\(http.statusCode))."))
        }
        return (data, http)
    }

    func get<T: Decodable>(_ path: String, as type: T.Type = T.self) async throws -> T {
        try Self.decoder.decode(T.self, from: try await data(request(path)).0)
    }

    @discardableResult
    func post(_ path: String, _ body: some Encodable) async throws -> Data {
        try await data(request(path, method: "POST", body: try Self.encoder.encode(body))).0
    }

    /// An image the server names: its own paths with the bearer token, anywhere else, such as Spotify's covers, without it.
    func image(_ address: String) async throws -> Data {
        if address.hasPrefix("/") { return try await data(request(address)).0 }
        guard let url = URL(string: address), url.scheme == "https" else { throw APIError(status: 0, message: "Not an image address.") }
        return try await Self.session.data(from: url).0
    }

    static func query(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: pathAllowed) ?? value }

    func home() async throws -> HomeSnapshot { try await get("/api/home") }

    func send(_ deviceId: String, _ command: DeviceCommand, pin: String?) async throws {
        let id = deviceId.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? deviceId
        _ = try await data(request("/api/devices/\(id)", method: "POST", body: try Self.encoder.encode(command), headers: pin.map { ["X-Hearth-Pin": $0] } ?? [:]))
    }

    func runScene(_ id: String) async throws -> SceneRun {
        let path = "/api/scenes/\(id.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? id)"
        return try Self.decoder.decode(SceneRun.self, from: try await data(request(path, method: "POST")).0)
    }

    func activity(before: String?) async throws -> ActivityPage {
        let query = before.flatMap { $0.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) }.map { "?before=\($0)" } ?? ""
        return try await get("/api/activity\(query)")
    }

    func automations() async throws -> [Automation] { try await get("/api/automations", as: AutomationList.self).automations }

    func background() async throws -> SyncedBackground? { try await get("/api/v1/background") }

    func photo(_ id: String) async throws -> Data { try await data(request("/api/backgrounds/\(id)")).0 }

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

    func signOut() async {
        _ = try? await data(request("/api/auth/sign-out", method: "POST", body: Data("{}".utf8)))
    }
}
