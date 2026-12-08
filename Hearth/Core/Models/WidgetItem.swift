import Foundation

/// One saved item a household widget shows, such as a bin, a dose, or a sticky note. `data` follows its kind's schema in `items.ts`.
struct WidgetItem: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var kind: String
    var data: JSONValue
    var position: Int
    var createdAt: String?

    func decoded<T: Decodable>(_ type: T.Type = T.self) -> T? { data.decode(T.self) }
}

extension [WidgetItem] {
    func of(_ kind: String) -> [WidgetItem] { filter { $0.kind == kind }.sorted { $0.position < $1.position } }
}
