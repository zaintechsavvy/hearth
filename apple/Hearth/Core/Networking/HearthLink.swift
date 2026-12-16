import Foundation

/// A link or QR code that points the app at a Hearth: `hearth://connect?server=`, `hearth://join?server=&invite=`, a
/// web invite such as `https://home.example/join/<code>`, any other Hearth address, or, with `bareCode`, an invite code alone.
enum HearthLink: Equatable {
    case connect(URL)
    case join(server: URL?, invite: String)

    init?(_ text: String, bareCode: Bool = false) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let components = URLComponents(string: text), components.scheme == "hearth" {
            let item = { (name: String) in components.queryItems?.first { $0.name == name }?.value }
            let server = item("server").flatMap(APIClient.normalize)
            switch components.host {
            case "connect": guard let server else { return nil }; self = .connect(server)
            case "join": guard let invite = item("invite"), !invite.isEmpty else { return nil }; self = .join(server: server, invite: invite)
            default: return nil
            }
        } else if bareCode, !text.contains("."), !text.contains("/") {
            self = .join(server: nil, invite: text)
        } else if let url = APIClient.normalize(text), var origin = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            let parts = url.pathComponents.filter { $0 != "/" }
            origin.path = ""
            origin.query = nil
            origin.fragment = nil
            guard let server = origin.url else { return nil }
            self = parts.count == 2 && parts[0] == "join" ? .join(server: server, invite: parts[1]) : .connect(server)
        } else {
            return nil
        }
    }

    var server: URL? {
        switch self {
        case .connect(let server): server
        case .join(let server, _): server
        }
    }
}
