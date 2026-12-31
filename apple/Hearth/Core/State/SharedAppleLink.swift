import CryptoKit
import Foundation

/// A portable reference for a saved *configuration*. The salt is public and
/// random per link. This limits correlation, not guessing. These references
/// are still derived from HomeKit and must be treated as private metadata.
struct SharedAppleLink: Equatable {
    enum Kind: String { case camera = "c", device = "d" }
    let kind: Kind
    private let salt: UUID
    private let digest: String
    var string: String { "homekit:v1.\(kind.rawValue).\(salt.uuidString).\(digest)" }

    init?(_ link: String?) {
        guard let link, link.utf8.count == 114 else { return nil }
        let parts = link.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "homekit:v1", let kind = Kind(rawValue: String(parts[1])),
              let salt = UUID(uuidString: String(parts[2])), parts[3].count == 64,
              parts[3].utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        self.kind = kind
        self.salt = salt
        digest = String(parts[3])
    }

    init(kind: Kind, fields: [String:String], salt: UUID = UUID()) {
        self.kind = kind
        self.salt = salt
        let values = ["home","room","name","type","service"].map {
            (fields[$0] ?? "").precomposedStringWithCanonicalMapping.lowercased()
        }
        var data = Data((kind.rawValue + salt.uuidString).utf8)
        for value in values {
            data.append(contentsOf: "\(value.utf8.count):".utf8)
            data.append(contentsOf: value.utf8)
        }
        digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func matches(_ fields: [String:String]) -> Bool {
        self == Self(kind: kind, fields: fields, salt: salt)
    }

    /// Never resolve an ambiguous reference to the first accessory in the list.
    func unique<T: Sequence>(_ candidates: T, fields: (T.Element) -> [String:String]) -> T.Element? {
        let hits = candidates.filter { matches(fields($0)) }
        return hits.count == 1 ? hits.first : nil
    }

    nonisolated static func fields(_ link: String) -> [String: String] {
        guard let start = link.firstIndex(of: "?"), let items = URLComponents(string: String(link[start...]))?.queryItems else { return [:] }
        return Dictionary(items.compactMap { item in item.value.flatMap { $0.isEmpty ? nil : (item.name, $0) } }, uniquingKeysWith: { first, _ in first })
    }

    /// Convert old links only when the person saves a page or scene. Never
    /// serialize the original identifiers, manufacturer, names or locations.
    static func portable(_ link: String, previous: String? = nil) throws -> String {
        if !Device.isHomeKit(link) || Self(link) != nil { return link }
        let kind: Kind = link.prefix(while: { $0 != "?" }).filter({ $0 == ":" }).count == 2 ? .device : .camera
        let fields = Self.fields(link)
        guard fields["name"] != nil, fields["home"] != nil, !link.hasPrefix("homekit:scene:") else {
            throw APIError(status: 0, message: "Choose the missing Apple Home accessory before saving.")
        }
        if let old = Self(previous), old.kind == kind, old.matches(fields) { return old.string }
        return Self(kind: kind, fields: fields).string
    }

    @MainActor static func layout(_ tiles: [SavedTile], stored: [SavedTile], source: (any HomeKitDeviceSource)?) throws -> [SavedTile] {
        let prior = Dictionary(stored.map { ($0.id,$0) }, uniquingKeysWith: { first, _ in first })
        func reference(_ link: String, old: String?) throws -> String {
            guard Device.isHomeKit(link), Self(link) == nil else { return link }
            let expanded = source?.link(link) ?? link
            return try portable(expanded, previous: old)
        }
        return try tiles.map { tile in
            var tile = tile
            let old = prior[tile.id]
            if let link = tile.link { tile.link = try reference(link, old: old?.link) }
            if let id = tile.when?.device?.id { tile.when?.device?.id = try reference(id, old: old?.when?.device?.id) }
            return tile
        }
    }

    /// Restrict shared references to the link/visibility fields on tiles and
    /// target IDs in scenes. Other endpoints still reject every Apple Home link.
    static func permits(_ request: URLRequest, json: JSONValue) -> Bool {
        guard let path = request.url?.path else { return false }
        if request.httpMethod == "PUT", path.hasSuffix("/api/v1/layout"),
           case .object(var root) = json, let tiles = root.removeValue(forKey: "tiles")?.array,
           !LocalAppleHome.containsReference(.object(root)) {
            return tiles.allSatisfy { item in
                guard case .object(var fields) = item else { return false }
                if Self(fields["link"]?.string) != nil { fields["link"] = nil }
                if case .object(var condition) = fields["when"], case .object(var rule) = condition["device"],
                   Self(rule["id"]?.string)?.kind == .device {
                    rule["id"] = nil
                    condition["device"] = .object(rule)
                    fields["when"] = .object(condition)
                }
                return !LocalAppleHome.containsReference(.object(fields))
            }
        }
        let create = path.hasSuffix("/api/v1/actions/createScene")
        guard request.httpMethod == "POST", create || path.hasSuffix("/api/v1/actions/updateScene"),
              case .object(var root) = json, var args = root.removeValue(forKey: "args")?.array,
              args.count == (create ? 1 : 2), case .object(var input) = args.removeLast(),
              let actions = input.removeValue(forKey: "actions")?.array,
              !LocalAppleHome.containsReference(.object(root)), !LocalAppleHome.containsReference(.array(args)),
              !LocalAppleHome.containsReference(.object(input)) else { return false }
        return actions.allSatisfy { action in
            guard case .object(var fields) = action else { return false }
            if Self(fields["deviceId"]?.string)?.kind == .device { fields["deviceId"] = nil }
            return !LocalAppleHome.containsReference(.object(fields))
        }
    }
}
